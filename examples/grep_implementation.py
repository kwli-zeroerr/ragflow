#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Grep（正则表达式搜索）实现示例
展示如何在Python中实现类似grep的功能
"""

import re
import os
from pathlib import Path
from typing import List, Tuple, Iterator, Optional
import mmap


# ============================================
# 方法1: 基础实现（逐行读取）
# ============================================

def grep_basic(file_path: str, pattern: str, case_sensitive: bool = True) -> List[Tuple[int, str]]:
    """
    基础grep实现 - 逐行读取文件
    
    Args:
        file_path: 文件路径
        pattern: 正则表达式模式
        case_sensitive: 是否区分大小写
    
    Returns:
        [(行号, 匹配行内容), ...]
    """
    results = []
    flags = 0 if case_sensitive else re.IGNORECASE
    compiled_pattern = re.compile(pattern, flags)
    
    try:
        with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
            for line_num, line in enumerate(f, start=1):
                if compiled_pattern.search(line):
                    results.append((line_num, line.rstrip()))
    except Exception as e:
        print(f"Error reading {file_path}: {e}")
    
    return results


# ============================================
# 方法2: 内存映射（适合大文件）
# ============================================

def grep_mmap(file_path: str, pattern: str, case_sensitive: bool = True) -> List[Tuple[int, str]]:
    """
    使用内存映射的grep实现 - 适合大文件
    
    优点：
    - 不将整个文件加载到内存
    - 性能更好（特别是大文件）
    """
    results = []
    flags = 0 if case_sensitive else re.IGNORECASE
    compiled_pattern = re.compile(pattern.encode('utf-8'), flags)
    
    try:
        with open(file_path, 'rb') as f:
            # 使用内存映射
            with mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as mm:
                # 按行迭代
                for line_num, line_bytes in enumerate(iter(mm.readline, b''), start=1):
                    if compiled_pattern.search(line_bytes):
                        try:
                            line = line_bytes.decode('utf-8', errors='ignore').rstrip()
                            results.append((line_num, line))
                        except UnicodeDecodeError:
                            continue
    except Exception as e:
        print(f"Error reading {file_path}: {e}")
    
    return results


# ============================================
# 方法3: 递归搜索目录（类似grep -r）
# ============================================

def grep_recursive(
    root_dir: str,
    pattern: str,
    file_extensions: Optional[List[str]] = None,
    case_sensitive: bool = True,
    exclude_dirs: Optional[List[str]] = None
) -> Iterator[Tuple[str, int, str]]:
    """
    递归搜索目录中的文件
    
    Args:
        root_dir: 根目录
        pattern: 正则表达式模式
        file_extensions: 文件扩展名过滤（如 ['.py', '.txt']）
        case_sensitive: 是否区分大小写
        exclude_dirs: 排除的目录（如 ['node_modules', '.git']）
    
    Yields:
        (文件路径, 行号, 匹配行内容)
    """
    flags = 0 if case_sensitive else re.IGNORECASE
    compiled_pattern = re.compile(pattern, flags)
    exclude_dirs = exclude_dirs or []
    
    root = Path(root_dir)
    
    for file_path in root.rglob('*'):
        # 跳过目录
        if file_path.is_dir():
            continue
        
        # 文件扩展名过滤
        if file_extensions and file_path.suffix not in file_extensions:
            continue
        
        # 排除目录
        if any(excluded in str(file_path) for excluded in exclude_dirs):
            continue
        
        try:
            with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
                for line_num, line in enumerate(f, start=1):
                    if compiled_pattern.search(line):
                        yield (str(file_path), line_num, line.rstrip())
        except Exception:
            continue


# ============================================
# 方法4: 高性能版本（多进程/多线程）
# ============================================

from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor
from functools import partial


def grep_file_worker(file_path: str, pattern: str, case_sensitive: bool = True) -> List[Tuple[int, str]]:
    """工作函数：处理单个文件"""
    return grep_basic(file_path, pattern, case_sensitive)


def grep_parallel(
    file_paths: List[str],
    pattern: str,
    case_sensitive: bool = True,
    max_workers: int = 4,
    use_processes: bool = False
) -> List[Tuple[str, int, str]]:
    """
    并行grep实现 - 同时搜索多个文件
    
    Args:
        file_paths: 文件路径列表
        pattern: 正则表达式模式
        case_sensitive: 是否区分大小写
        max_workers: 最大工作线程/进程数
        use_processes: 是否使用进程池（CPU密集型）还是线程池（IO密集型）
    
    Returns:
        [(文件路径, 行号, 匹配行内容), ...]
    """
    results = []
    executor_class = ProcessPoolExecutor if use_processes else ThreadPoolExecutor
    worker = partial(grep_file_worker, pattern=pattern, case_sensitive=case_sensitive)
    
    with executor_class(max_workers=max_workers) as executor:
        futures = {executor.submit(worker, fp): fp for fp in file_paths}
        
        for future in futures:
            file_path = futures[future]
            try:
                matches = future.result()
                for line_num, line in matches:
                    results.append((file_path, line_num, line))
            except Exception as e:
                print(f"Error processing {file_path}: {e}")
    
    return results


# ============================================
# 方法5: 类似ripgrep的实现（流式处理）
# ============================================

def grep_streaming(file_path: str, pattern: str, case_sensitive: bool = True) -> Iterator[Tuple[int, str]]:
    """
    流式grep实现 - 边读边处理，适合大文件
    
    优点：
    - 内存占用小
    - 可以立即返回结果（不需要等全部处理完）
    """
    flags = 0 if case_sensitive else re.IGNORECASE
    compiled_pattern = re.compile(pattern, flags)
    
    try:
        with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
            for line_num, line in enumerate(f, start=1):
                if compiled_pattern.search(line):
                    yield (line_num, line.rstrip())
    except Exception as e:
        print(f"Error reading {file_path}: {e}")


# ============================================
# 方法6: 带上下文的行（类似grep -C）
# ============================================

def grep_with_context(
    file_path: str,
    pattern: str,
    context_lines: int = 2,
    case_sensitive: bool = True
) -> List[Tuple[int, str, bool]]:
    """
    带上下文的grep实现
    
    Returns:
        [(行号, 行内容, 是否匹配), ...]
    """
    results = []
    flags = 0 if case_sensitive else re.IGNORECASE
    compiled_pattern = re.compile(pattern, flags)
    
    lines = []
    try:
        with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
            lines = list(enumerate(f, start=1))
    except Exception as e:
        print(f"Error reading {file_path}: {e}")
        return results
    
    matched_line_nums = set()
    for line_num, line in lines:
        if compiled_pattern.search(line):
            matched_line_nums.add(line_num)
    
    # 收集匹配行及其上下文
    for line_num, line in lines:
        is_match = line_num in matched_line_nums
        distance_to_match = min(
            abs(line_num - m) for m in matched_line_nums
        ) if matched_line_nums else float('inf')
        
        if is_match or distance_to_match <= context_lines:
            results.append((line_num, line.rstrip(), is_match))
    
    return results


# ============================================
# 使用示例
# ============================================

if __name__ == "__main__":
    # 示例1: 基础搜索
    print("=== 基础grep示例 ===")
    results = grep_basic(
        file_path="rag/nlp/search.py",
        pattern=r"def retrieval",
        case_sensitive=False
    )
    for line_num, line in results[:5]:  # 只显示前5个
        print(f"{line_num}: {line}")
    
    # 示例2: 递归搜索
    print("\n=== 递归搜索示例 ===")
    for file_path, line_num, line in list(grep_recursive(
        root_dir="rag",
        pattern=r"class.*Dealer",
        file_extensions=['.py'],
        exclude_dirs=['__pycache__', '.git']
    ))[:5]:  # 只显示前5个
        print(f"{file_path}:{line_num}: {line}")
    
    # 示例3: 流式处理
    print("\n=== 流式处理示例 ===")
    for line_num, line in list(grep_streaming(
        file_path="rag/nlp/search.py",
        pattern=r"import"
    ))[:5]:
        print(f"{line_num}: {line}")
    
    # 示例4: 带上下文
    print("\n=== 带上下文示例 ===")
    for line_num, line, is_match in grep_with_context(
        file_path="rag/nlp/search.py",
        pattern=r"def retrieval",
        context_lines=2
    )[:10]:
        prefix = ">>>" if is_match else "   "
        print(f"{prefix} {line_num}: {line}")


# ============================================
# 性能优化技巧
# ============================================

"""
1. 预编译正则表达式
   - 使用 re.compile() 避免重复编译

2. 使用内存映射（mmap）
   - 大文件时性能更好，不占用全部内存

3. 并行处理
   - 多文件搜索时使用线程池/进程池

4. 流式处理
   - 大文件时使用生成器，边读边处理

5. 早期退出
   - 如果只需要第一个匹配，找到后立即返回

6. 字符编码
   - 使用 errors='ignore' 处理编码错误

7. 文件过滤
   - 搜索前先过滤文件类型，避免不必要的文件
"""

