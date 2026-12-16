"""프로젝트 루트에서 python -m backend.start_gemini 로 실행한다."""
import getpass
import os
import socket

import uvicorn


def main():
    with socket.socket() as probe:
        if probe.connect_ex(("127.0.0.1", 8000)) == 0:
            raise SystemExit("기존 분석 서버를 먼저 종료해 주세요. 서버 창에서 Ctrl+C를 누르면 됩니다.")
    key = os.getenv("GEMINI_API_KEY", "").strip()
    if not key:
        key = getpass.getpass("Gemini API 키 입력 (화면에 표시되지 않음) > ").strip()
    if not key:
        raise SystemExit("키가 없어 시작하지 않았습니다.")
    os.environ["GEMINI_API_KEY"] = key
    uvicorn.run("backend.main:app", host="127.0.0.1", port=8000)


if __name__ == "__main__":
    main()
