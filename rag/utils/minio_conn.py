#
#  Copyright 2025 The InfiniFlow Authors. All Rights Reserved.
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

import logging
import time
from minio import Minio
from minio.commonconfig import CopySource
from minio.error import S3Error
from io import BytesIO
from rag import settings
from rag.utils import singleton


@singleton
class RAGFlowMinio:
    def __init__(self):
        self.conn = None
        self.bucket_name = "rag"  # 统一使用 rag bucket
        self.__open__()

    def __open__(self):
        try:
            if self.conn:
                self.__close__()
        except Exception:
            pass

        try:
            self.conn = Minio(settings.MINIO["host"],
                              access_key=settings.MINIO["user"],
                              secret_key=settings.MINIO["password"],
                              secure=False
                              )
            # 确保 rag bucket 存在（这是唯一允许的 bucket）
            if not self.conn.bucket_exists(self.bucket_name):
                self.conn.make_bucket(self.bucket_name)
                logging.info(f"Created bucket: {self.bucket_name}")
            
            # 安全措施：禁止创建其他 bucket
            # 所有操作都必须通过 self.bucket_name (rag) 进行
        except Exception:
            logging.exception(
                "Fail to connect %s " % settings.MINIO["host"])
    
    def _get_object_path(self, bucket, filename):
        """将 bucket（知识库ID）和文件名转换为 rag bucket 中的路径"""
        # 路径格式：{知识库ID}/{文件名}
        return f"{bucket}/{filename}"

    def __close__(self):
        del self.conn
        self.conn = None

    def health(self):
        bucket, fnm, binary = "txtxtxtxt1", "txtxtxtxt1", b"_t@@@1"
        object_path = self._get_object_path(bucket, fnm)
        r = self.conn.put_object(self.bucket_name, object_path,
                                 BytesIO(binary),
                                 len(binary)
                                 )
        return r

    def put(self, bucket, fnm, binary, tenant_id=None):
        """存储文件到 rag bucket，路径为 {bucket}/{fnm}"""
        for _ in range(3):
            try:
                # 确保 rag bucket 存在
                if not self.conn.bucket_exists(self.bucket_name):
                    self.conn.make_bucket(self.bucket_name)
                
                # 构建对象路径：{知识库ID}/{文件名}
                object_path = self._get_object_path(bucket, fnm)
                
                r = self.conn.put_object(self.bucket_name, object_path,
                                         BytesIO(binary),
                                         len(binary)
                                         )
                return r
            except Exception:
                logging.exception(f"Fail to put {self.bucket_name}/{bucket}/{fnm}:")
                self.__open__()
                time.sleep(1)

    def rm(self, bucket, fnm, tenant_id=None):
        """从 rag bucket 删除文件"""
        try:
            object_path = self._get_object_path(bucket, fnm)
            self.conn.remove_object(self.bucket_name, object_path)
        except Exception:
            logging.exception(f"Fail to remove {self.bucket_name}/{bucket}/{fnm}:")

    def get(self, bucket, filename, tenant_id=None):
        """从 rag bucket 获取文件"""
        for _ in range(1):
            try:
                object_path = self._get_object_path(bucket, filename)
                r = self.conn.get_object(self.bucket_name, object_path)
                return r.read()
            except Exception:
                logging.exception(f"Fail to get {self.bucket_name}/{bucket}/{filename}")
                self.__open__()
                time.sleep(1)
        return

    def obj_exist(self, bucket, filename, tenant_id=None):
        """检查 rag bucket 中文件是否存在"""
        try:
            if not self.conn.bucket_exists(self.bucket_name):
                return False
            object_path = self._get_object_path(bucket, filename)
            if self.conn.stat_object(self.bucket_name, object_path):
                return True
            else:
                return False
        except S3Error as e:
            if e.code in ["NoSuchKey", "NoSuchBucket", "ResourceNotFound"]:
                return False
        except Exception:
            logging.exception(f"obj_exist {self.bucket_name}/{bucket}/{filename} got exception")
            return False

    def bucket_exists(self, bucket):
        """检查 rag bucket 是否存在（bucket 参数保留兼容性，实际总是检查 rag bucket）
        
        注意：这个方法不应该被用来检查知识库 bucket，因为现在所有数据都在 rag bucket 中。
        如果外部代码调用此方法检查知识库 bucket，应该总是返回 True（因为 rag bucket 存在）。
        
        所有 MinIO 操作都必须在 rag bucket 中进行，不允许创建其他 bucket。
        """
        try:
            # 总是检查 rag bucket 是否存在（这是唯一允许的 bucket）
            # bucket 参数被忽略，因为所有数据都在 rag bucket 中
            return self.conn.bucket_exists(self.bucket_name)
        except S3Error as e:
            if e.code in ["NoSuchKey", "NoSuchBucket", "ResourceNotFound"]:
                return False
        except Exception:
            logging.exception(f"bucket_exist {self.bucket_name} got exception")
            return False

    def get_presigned_url(self, bucket, fnm, expires, tenant_id=None):
        """获取 rag bucket 中文件的预签名 URL"""
        for _ in range(10):
            try:
                object_path = self._get_object_path(bucket, fnm)
                return self.conn.get_presigned_url("GET", self.bucket_name, object_path, expires)
            except Exception:
                logging.exception(f"Fail to get_presigned {self.bucket_name}/{bucket}/{fnm}:")
                self.__open__()
                time.sleep(1)
        return

    def remove_bucket(self, bucket):
        """删除 rag bucket 中某个知识库的所有文件"""
        try:
            if not self.conn.bucket_exists(self.bucket_name):
                return
            # 列出该知识库的所有对象（前缀为 {bucket}/）
            objects_to_delete = self.conn.list_objects(self.bucket_name, prefix=f"{bucket}/", recursive=True)
            for obj in objects_to_delete:
                self.conn.remove_object(self.bucket_name, obj.object_name)
        except Exception:
            logging.exception(f"Fail to remove files for knowledgebase {bucket} in {self.bucket_name}")

    def copy(self, src_bucket, src_path, dest_bucket, dest_path):
        """在 rag bucket 内复制文件"""
        try:
            if not self.conn.bucket_exists(self.bucket_name):
                self.conn.make_bucket(self.bucket_name)

            src_object_path = self._get_object_path(src_bucket, src_path)
            dest_object_path = self._get_object_path(dest_bucket, dest_path)

            try:
                self.conn.stat_object(self.bucket_name, src_object_path)
            except Exception as e:
                logging.exception(f"Source object not found: {self.bucket_name}/{src_object_path}, {e}")
                return False

            self.conn.copy_object(
                self.bucket_name,
                dest_object_path,
                CopySource(self.bucket_name, src_object_path),
            )
            return True

        except Exception:
            logging.exception(f"Fail to copy {self.bucket_name}/{src_bucket}/{src_path} -> {self.bucket_name}/{dest_bucket}/{dest_path}")
            return False

    def move(self, src_bucket, src_path, dest_bucket, dest_path):
        """在 rag bucket 内移动文件"""
        try:
            if self.copy(src_bucket, src_path, dest_bucket, dest_path):
                self.rm(src_bucket, src_path)
                return True
            else:
                logging.error(f"Copy failed, move aborted: {self.bucket_name}/{src_bucket}/{src_path}")
                return False
        except Exception:
            logging.exception(f"Fail to move {self.bucket_name}/{src_bucket}/{src_path} -> {self.bucket_name}/{dest_bucket}/{dest_path}")
            return False
