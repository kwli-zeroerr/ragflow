#!/usr/bin/env python3
#
# Script to change user account password in RAGFlow
# Usage: python change_password.py <email> <new_password>
#

import sys
import os

# Add the project root to Python path
project_root = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, project_root)

from api import settings
from api.db.db_models import init_database_tables
from api.db.services.user_service import UserService
from api.utils.log_utils import init_root_logger

# Initialize logger
init_root_logger("change_password")

def change_password(email, new_password):
    """
    Change the password for a user account.
    
    Args:
        email: User's email address
        new_password: New password to set
    """
    try:
        # Initialize settings (loads database config, etc.)
        settings.init_settings()
        
        # Initialize database
        init_database_tables()
        
        # Find user by email
        users = UserService.query(email=email)
        if not users:
            print(f"❌ Error: No account found with email: {email}")
            return False
        
        if len(users) > 1:
            print(f"⚠️  Warning: Multiple accounts found with email: {email}")
            print("   Updating the first account...")
        
        user = users[0]
        user_id = user.id
        
        # Update password
        UserService.update_user_password(user_id, new_password)
        
        print(f"✅ Successfully changed password for account: {email}")
        print(f"   User ID: {user_id}")
        print(f"   Nickname: {user.nickname}")
        return True
        
    except Exception as e:
        print(f"❌ Error changing password: {str(e)}")
        import traceback
        traceback.print_exc()
        return False


def main():
    """Main function to handle command line arguments."""
    if len(sys.argv) != 3:
        print("Usage: python change_password.py <email> <new_password>")
        print("\nExample:")
        print("  python change_password.py user@example.com MyNewPassword123")
        sys.exit(1)
    
    email = sys.argv[1].strip()
    new_password = sys.argv[2]
    
    if not email:
        print("❌ Error: Email cannot be empty")
        sys.exit(1)
    
    if not new_password:
        print("❌ Error: New password cannot be empty")
        sys.exit(1)
    
    # Confirm action
    print(f"Changing password for account: {email}")
    print("⚠️  This will update the password in the database.")
    response = input("Continue? (yes/no): ").strip().lower()
    
    if response not in ['yes', 'y']:
        print("Operation cancelled.")
        sys.exit(0)
    
    # Change password
    success = change_password(email, new_password)
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()

