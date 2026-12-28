#!/usr/bin/env python3
"""A compact, dependency-free live system monitor for Ghostty."""

from __future__ import annotations

import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path


RESET = "\033[0m"
ANSI = re.compile(r"\033\[[0-9;]*m")
DIM = "\033[38;2;105;105;112m"
CYAN = "\033[38;2;169;71;94m"
MINT = "\033[38;2;169;71;94m"
BLUE = "\033[38;2;164;158;162m"
AMBER = "\033[38;2;174;128;102m"
WHITE = "\033[38;2;218;211;214m"
RED = "\033[38;2;169;71;94m"


def color(text: str, tint: str) -> str:
    return f"{tint}{text}{RESET}"


def cpu_ticks() -> tuple[int, int]:
    try:
        values = list(map(int, open("/proc/stat", encoding="ascii").readline().split()[1:]))
        return sum(values), values[3] + (values[4] if len(values) > 4 else 0)
    except (OSError, ValueError, IndexError):
        return 0, 0


def cpu_percent() -> float | None:
    before = cpu_ticks()
    time.sleep(0.12)
    after = cpu_ticks()
    total, idle = after[0] - before[0], after[1] - before[1]
    return max(0.0, min(100.0, 100 * (total - idle) / total)) if total > 0 else None


def memory() -> tuple[int, int] | None:
    try:
        values = {}
        with open("/proc/meminfo", encoding="ascii") as source:
            for line in source:
                key, raw = line.split(":", 1)
                values[key] = int(raw.split()[0])
        total = values["MemTotal"]
        available = values.get("MemAvailable", values.get("MemFree", 0))
        return total - available, total
    except (OSError, ValueError, KeyError):
        return None


def activity_counters() -> dict[str, int]:
    """Read cumulative bytes for physical network and whole-disk devices."""
    counters = {"rx": 0, "tx": 0, "read": 0, "write": 0}
    try:
        with open("/proc/net/dev", encoding="ascii") as source:
            for line in source.readlines()[2:]:
                interface, raw = line.split(":", 1)
                interface = interface.strip()
                fields = raw.split()
                if interface == "lo" or len(fields) < 9:
                    continue
                if not (Path("/sys/class/net") / interface / "device").exists():
                    continue
                counters["rx"] += int(fields[0])
                counters["tx"] += int(fields[8])
    except (OSError, ValueError):
        pass

    try:
        whole_disks = {entry.name for entry in Path("/sys/block").iterdir()}
        with open("/proc/diskstats", encoding="ascii") as source:
            for line in source:
                fields = line.split()
                if len(fields) < 10 or fields[2] not in whole_disks:
                    continue
                name = fields[2]
                if name.startswith(("loop", "ram", "zram", "dm-", "md", "sr")):
                    continue
                counters["read"] += int(fields[5]) * 512
                counters["write"] += int(fields[9]) * 512
    except (OSError, ValueError):
        pass
    return counters


def activity_rates() -> dict[str, float] | None:
    current = activity_counters()
    now = time.monotonic()
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    cache_dir = Path(runtime) if runtime else Path.home() / ".cache"
    state_path = cache_dir / "ghostty-nexus-io.json"
    previous = None
    try:
        previous = json.loads(state_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        pass

    rates = None
    if isinstance(previous, dict):
        try:
            elapsed = now - float(previous["time"])
            if elapsed > 0:
                rates = {
                    key: max(0, current[key] - int(previous[key])) / elapsed
                    for key in current
                }
        except (KeyError, TypeError, ValueError):
            pass

    try:
        cache_dir.mkdir(parents=True, exist_ok=True)
        tmp_path = state_path.with_name(f"{state_path.name}.{os.getpid()}.tmp")
        tmp_path.write_text(json.dumps({"time": now, **current}), encoding="utf-8")
        os.replace(tmp_path, state_path)
    except OSError:
        pass
    return rates


def format_rate(bytes_per_second: float) -> str:
    if bytes_per_second >= 1024**2:
        return f"{bytes_per_second / 1024**2:.1f} MiB/s"
    if bytes_per_second >= 1024:
        return f"{bytes_per_second / 1024:.0f} KiB/s"
    return f"{bytes_per_second:.0f} B/s"


def uptime_text() -> str:
    try:
        seconds = int(float(open("/proc/uptime", encoding="ascii").read().split()[0]))
        days, seconds = divmod(seconds, 86400)
        hours, seconds = divmod(seconds, 3600)
        minutes = seconds // 60
        return f"{days}d {hours:02}h {minutes:02}m" if days else f"{hours:02}h {minutes:02}m"
    except (OSError, ValueError, IndexError):
        return "unavailable"


def process_rows() -> list[tuple[str, str, str, str]]:
    try:
        result = subprocess.run(
            ["ps", "-eo", "pid=,comm=,%cpu=,%mem=", "--sort=-%cpu"],
            check=True,
            capture_output=True,
            text=True,
            timeout=2,
        )
        rows = []
        for line in result.stdout.splitlines()[:6]:
            fields = line.split(None, 3)
            if len(fields) == 4:
                pid, name, cpu, mem = fields
                rows.append((pid, name, cpu, mem))
        return rows
    except (OSError, subprocess.SubprocessError):
        return []


def bar(value: float, width: int = 16) -> str:
    filled = round(width * max(0, min(value, 100)) / 100)
    tint = RED if value >= 85 else AMBER if value >= 65 else MINT
    return color("▰" * filled, tint) + color("▱" * (width - filled), DIM)


def render() -> None:
    width = max(72, min(shutil.get_terminal_size((92, 24)).columns, 120))
    inner = width - 4
    cpu = cpu_percent()
    mem = memory()
    disk = shutil.disk_usage(os.path.abspath(os.sep))
    disk_pct = 100 * disk.used / disk.total if disk.total else 0
    load = os.getloadavg()[0] if hasattr(os, "getloadavg") else 0.0
    cpu_value = cpu if cpu is not None else 0.0
    mem_pct = 100 * mem[0] / mem[1] if mem and mem[1] else 0.0
    host = os.uname().nodename.split(".")[0].upper()
    stamp = datetime.datetime.now().astimezone().strftime("%a %d %b  %H:%M:%S %Z")

    def edge(left: str, fill: str, right: str) -> str:
        return color(left + fill * inner + right, CYAN)

    def row(content: str) -> str:
        visible_length = len(ANSI.sub("", content))
        return color("║", CYAN) + " " + content + " " * max(0, inner - visible_length) + " " + color("║", CYAN)

    def cell(content: str, width: int, align: str = "left") -> str:
        padding = max(0, width - len(ANSI.sub("", content)))
        return (" " * padding + content) if align == "right" else (content + " " * padding)

    def metric(label: str, value: float, detail: str) -> str:
        return f"{cell(color(label, DIM), 14)} {bar(value)} {cell(color(f'{value:5.1f}%', WHITE), 7, 'right')}  {color(detail, DIM)}"

    print()
    print(edge("╔", "═", "╗"))
    title = f"  SYSTEM TELEMETRY     {color('· SNAPSHOT', MINT)}"
    print(row(title))
    print(row(f"  {color(host, BLUE)}  ·  {color(stamp, DIM)}  ·  UPTIME {color(uptime_text(), WHITE)}"))
    print(edge("╠", "═", "╣"))
    print(row(f"  {color('LIVE VITALS', CYAN)}   {color('LOAD', DIM)} {color(f'{load:.2f}', WHITE)}"))
    print(row("  " + metric("CORE LOAD", cpu_value, "aggregate CPU")))
    if mem:
        used, total = mem
        mem_detail = f"{used / 1024 / 1024:.1f} / {total / 1024 / 1024:.1f} GiB"
        print(row("  " + metric("MEMORY", mem_pct, mem_detail)))
    else:
        print(row(f"  {color('MEMORY', DIM):<14} {color('telemetry unavailable', DIM)}"))
    print(row("  " + metric("ROOT VOLUME", disk_pct, f"{disk.used / 1024**3:.0f} / {disk.total / 1024**3:.0f} GiB")))
    print(edge("╠", "═", "╣"))
    print(row(f"  {color('PROCESS RADAR', CYAN)}   {color('TOP PROCESSES  /  CPU PRIORITY', DIM)}"))
    header = f"  {cell(color('PID', DIM), 8)}{cell(color('PROCESS', DIM), 24)}{cell(color('CPU', DIM), 7, 'right')}  {cell(color('MEM', DIM), 7, 'right')}"
    print(row(header))
    rows = process_rows()
    for pid, name, proc_cpu, proc_mem in rows[:5]:
        safe_name = name[:20]
        entry = f"  {cell(color(pid, DIM), 8)}{cell(color(safe_name, WHITE), 24)}{cell(color(proc_cpu + '%', MINT), 7, 'right')}  {cell(color(proc_mem + '%', BLUE), 7, 'right')}"
        print(row(entry))
    if not rows:
        print(row(f"  {color('Process telemetry unavailable', DIM)}"))
    print(edge("╠", "═", "╣"))
    print(row(f"  {color('PROMPT', CYAN)}  ·  {color('CPU / RAM / DISK update after each command', DIM)}"))
    print(edge("╚", "═", "╝"))
    print()


def status_line() -> str:
    cpu = cpu_percent()
    mem = memory()
    rates = activity_rates()
    values = []
    if cpu is not None:
        values.append(f"CPU {cpu:.0f}%")
    if mem and mem[1]:
        values.append(f"RAM {100 * mem[0] / mem[1]:.0f}%")
    if rates:
        values.extend(
            (
                f"NET RX {format_rate(rates['rx'])} TX {format_rate(rates['tx'])}",
                f"DISK R {format_rate(rates['read'])} W {format_rate(rates['write'])}",
            )
        )
    else:
        values.extend(("NET RX — TX —", "DISK R — W —"))
    return "  ".join(values)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--status", action="store_true", help="print a compact prompt status")
    args = parser.parse_args()
    if args.status:
        print(status_line())
        return 0
    if not sys.stdout.isatty():
        return 0
    render()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
