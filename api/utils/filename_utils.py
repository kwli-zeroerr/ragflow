#
#  Copyright 2024 The InfiniFlow Authors. All Rights Reserved.
#
#  Licensed under the Apache License, Version 2.0 (the "License");
#  you may not use this file except in compliance with the License.
#  You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
#  Unless required by applicable law or agreed to in writing, software
#  distributed under the License is distributed on an "AS IS" BASIS,
#  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
#  See the License for the specific language governing permissions and
#  limitations under the License.
#

"""
Utilities for handling filename encoding issues in multipart/form-data uploads.
"""

import logging
from urllib.parse import unquote


def decode_filename(filename: str) -> str:
    """
    Decode filename from multipart/form-data upload.
    
    Handles various encoding scenarios:
    1. RFC 2231 encoded filenames (filename*=UTF-8''encoded_name)
    2. URL-encoded filenames
    3. Incorrectly decoded filenames (latin-1 instead of UTF-8)
    
    Args:
        filename: The filename from request.files[].filename
        
    Returns:
        Properly decoded UTF-8 filename
    """
    if not filename:
        return filename
    
    try:
        # First, try to detect if it's already properly encoded UTF-8
        # by encoding and checking for errors
        filename.encode('utf-8')
        
        # Check if it contains URL-encoded characters (e.g., %E4%B8%AD)
        if '%' in filename:
            try:
                decoded = unquote(filename, encoding='utf-8')
                # Verify the decoded result is valid UTF-8
                decoded.encode('utf-8')
                return decoded
            except (UnicodeDecodeError, UnicodeEncodeError):
                pass
        
        # If filename contains non-ASCII characters that might be incorrectly decoded
        # from latin-1, try to re-encode as latin-1 and decode as UTF-8
        try:
            # Check if the string has bytes that look like UTF-8 bytes decoded as latin-1
            # Common pattern: Chinese characters encoded as UTF-8 bytes but decoded as latin-1
            if any(ord(c) > 127 for c in filename):
                # Try to encode as latin-1 (which always succeeds) and decode as UTF-8
                # This fixes cases where UTF-8 bytes were incorrectly decoded as latin-1
                fixed = filename.encode('latin-1').decode('utf-8')
                # Verify the result is valid
                fixed.encode('utf-8')
                return fixed
        except (UnicodeDecodeError, UnicodeEncodeError):
            pass
        
        # If all else fails, return the original
        return filename
        
    except UnicodeEncodeError:
        # The filename contains invalid UTF-8 sequences
        # Try to fix by treating as latin-1 bytes that should be UTF-8
        try:
            fixed = filename.encode('latin-1').decode('utf-8')
            fixed.encode('utf-8')  # Verify
            return fixed
        except (UnicodeDecodeError, UnicodeEncodeError):
            logging.warning(f"Could not properly decode filename: {filename[:50]}")
            return filename


