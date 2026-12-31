# RustDesk 看门狗启动器（由计划任务 RustDesk-LAN-Watchdog 用 pythonw.exe 调用，全程无控制台窗口）
# 以 CREATE_NO_WINDOW 隐藏启动 watchdog.ps1，并把它绑进 Job Object（本进程结束时自动连带结束看门狗，
# 因此 Stop-ScheduledTask 能真正停掉看门狗，且绝不会有黑框）。
# 同名互斥量保证同时只有一个看门狗实例。
import ctypes
import subprocess
import sys
import time
from ctypes import wintypes

POWERSHELL = r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
SCRIPT = r'D:\Tools\RustDesk\watchdog.ps1'
CREATE_NO_WINDOW = 0x08000000

kernel32 = ctypes.windll.kernel32

# Job Object with KILL_ON_JOB_CLOSE
JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000


class JOBOBJECT_BASIC_LIMIT_INFORMATION(ctypes.Structure):
    _fields_ = [
        ('PerProcessUserTimeLimit', wintypes.LARGE_INTEGER),
        ('PerJobUserTimeLimit', wintypes.LARGE_INTEGER),
        ('LimitFlags', wintypes.DWORD),
        ('MinimumWorkingSetSize', ctypes.c_size_t),
        ('MaximumWorkingSetSize', ctypes.c_size_t),
        ('ActiveProcessLimit', wintypes.DWORD),
        ('Affinity', ctypes.c_size_t),
        ('PriorityClass', wintypes.DWORD),
        ('SchedulingClass', wintypes.DWORD),
    ]


class IO_COUNTERS(ctypes.Structure):
    _fields_ = [
        ('ReadOperationCount', ctypes.c_ulonglong),
        ('WriteOperationCount', ctypes.c_ulonglong),
        ('OtherOperationCount', ctypes.c_ulonglong),
        ('ReadTransferCount', ctypes.c_ulonglong),
        ('WriteTransferCount', ctypes.c_ulonglong),
        ('OtherTransferCount', ctypes.c_ulonglong),
    ]


class JOBOBJECT_EXTENDED_LIMIT_INFORMATION(ctypes.Structure):
    _fields_ = [
        ('BasicLimitInformation', JOBOBJECT_BASIC_LIMIT_INFORMATION),
        ('IoInfo', IO_COUNTERS),
        ('ProcessMemoryLimit', ctypes.c_size_t),
        ('JobMemoryLimit', ctypes.c_size_t),
        ('PeakProcessMemoryUsed', ctypes.c_size_t),
        ('PeakJobMemoryUsed', ctypes.c_size_t),
    ]


def make_kill_job():
    job = kernel32.CreateJobObjectW(None, None)
    if not job:
        return None
    info = JOBOBJECT_EXTENDED_LIMIT_INFORMATION()
    info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    ok = kernel32.SetInformationJobObject(job, 9, ctypes.byref(info), ctypes.sizeof(info))
    return job if ok else None


def main():
    kernel32.CreateMutexW(None, False, 'Local\\RustDeskWatchdogSingleton')
    # 若已有实例持有互斥量（GetLastError == ERROR_ALREADY_EXISTS），直接退出，避免双看门狗
    if kernel32.GetLastError() == 183:
        return

    job = make_kill_job()
    p = subprocess.Popen(
        [POWERSHELL, '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', SCRIPT],
        creationflags=CREATE_NO_WINDOW,
        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        close_fds=True,
    )
    if job:
        kernel32.AssignProcessToJobObject(job, wintypes.HANDLE(int(p._handle)))
    p.wait()


if __name__ == '__main__':
    main()
