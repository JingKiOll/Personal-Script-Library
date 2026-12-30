#!/usr/bin/env python3
"""本地 CORS 静态文件服务：供油猴「URL 首次导入」与「磁盘直同步 fetch」使用。
仅监听 127.0.0.1，不对外暴露；带 Access-Control-Allow-Origin: *；端口占用时自动换空闲端口。

用法（后台运行一次即可，任务结束用 TaskStop 停掉）：
  python local_server.py --dir "D:/path/to/scripts" --port 8766
启动后 stdout 第一行输出：READY http://127.0.0.1:<port>/
"""
import argparse
import functools
import http.server


class CORSHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        super().end_headers()

    def do_OPTIONS(self):
        self.send_response(204)
        self.end_headers()

    def log_message(self, fmt, *args):
        pass  # 静默访问日志，避免后台任务输出堆积


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default=".", help="要提供的目录（默认当前目录）")
    ap.add_argument("--port", type=int, default=8766, help="首选端口（被占用则自动改用系统空闲端口）")
    args = ap.parse_args()

    handler = functools.partial(CORSHandler, directory=args.dir)
    try:
        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), handler)
    except OSError:
        httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
    print(f"READY http://127.0.0.1:{httpd.server_address[1]}/", flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()
