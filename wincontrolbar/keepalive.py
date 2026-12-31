# WinControlBar 自动恢复守护（由 pythonw.exe 运行，全程无控制台窗口）
# 由计划任务 WinControlBar-KeepAlive 每 2 分钟调用一次。
# 若 WinControlBar 不在运行则拉起（--background），并写入 keepalive.log。
# 注意：手动托盘退出 WinControlBar 后最多 2 分钟会被本守护重新拉起；
#       想彻底关闭请先 Disable-ScheduledTask -TaskName 'WinControlBar-KeepAlive' 再退出。
import ctypes
import datetime
import os
import subprocess

APP = r'D:\Tools\WinControlBar\app\WinControlBar.exe'
LOG = r'D:\Tools\WinControlBar\keepalive.log'
CREATE_NO_WINDOW = 0x08000000
kernel32 = ctypes.windll.kernel32


def proc_running(name):
    # 用 tasklist 过滤映像名（pythonw 下隐藏执行，无窗口）
    r = subprocess.run(['tasklist', '/FI', 'IMAGENAME eq ' + name, '/NH'],
                       capture_output=True, text=True, creationflags=CREATE_NO_WINDOW)
    return name.lower() in r.stdout.lower()


def main():
    try:
        if not proc_running('WinControlBar.exe') and os.path.exists(APP):
            subprocess.Popen([APP, '--background'], creationflags=CREATE_NO_WINDOW, cwd=os.path.dirname(APP))
            ts = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')
            with open(LOG, 'a', encoding='utf-8') as f:
                f.write(f'{ts} restarted WinControlBar (--background)\n')
    except Exception as e:  # 守护本身绝不弹窗/崩溃
        try:
            with open(LOG, 'a', encoding='utf-8') as f:
                f.write(f"{datetime.datetime.now():%Y-%m-%d %H:%M:%S} error: {e}\n")
        except Exception:
            pass


if __name__ == '__main__':
    main()
