#!/usr/bin/env python3
"""
Record the Nano ESP32's serial output to CSV files.

Every line the board sends is saved with the date and time it was received, in a
separate CSV per sensor:

    recordings/<start>_ppg.csv           timestamp, device_time_s, red, ir, green, bpm
    recordings/<start>_fluorescence.csv  timestamp, device_time_s, pd0_V, pd1_V, norm
    recordings/<start>_log.txt           board status messages (lines starting with '#')

<start> is when the recording began, e.g. 2026-12-01_14-32-05.
A sensor's CSV is only created once that sensor actually sends data.

Columns:
    timestamp      computer date/time the line arrived (YYYY-MM-DD HH:MM:SS.mmm)
    device_time_s  the board's own sample clock; use this for exact sample spacing,
                   because USB delivers lines in small bursts

Usage (from the project folder):
    .venv/bin/python scripts/record.py                  # auto-detect the Nano, Ctrl+C to stop
    .venv/bin/python scripts/record.py --duration 60    # stop after 60 s
    .venv/bin/python scripts/record.py --port /dev/cu.usbmodem1101

Close the PlatformIO serial monitor first: only one program can use the port at a time.
"""

import argparse
import csv
import sys
import time
from datetime import datetime
from pathlib import Path

try:
    import serial
    from serial.tools import list_ports
except ImportError:
    sys.exit("pyserial is not installed. Run:  .venv/bin/pip install -r scripts/requirements.txt")

NANO_ESP32_VID = 0x2341
NANO_ESP32_PID = 0x0070
DEFAULT_OUT_DIR = Path(__file__).resolve().parent.parent / "recordings"

STREAMS = {
    # kind: (file suffix, CSV header)
    "ppg": ("ppg", ["timestamp", "device_time_s", "red", "ir", "green", "bpm"]),
    "fluo": ("fluorescence", ["timestamp", "device_time_s", "pd0_V", "pd1_V", "norm"]),
}


def timestamp_now():
    return datetime.now().strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]


def parse_line(line):
    """
    Classify one line from the board.
    Returns (kind, values): kind is 'ppg', 'fluo', 'status' or None (unrecognised).
    Values are kept as the board's original text so no precision is lost.
    """
    if line.startswith("#"):
        return "status", line.lstrip("#").strip()

    parts = line.split()
    try:
        # PPG <time_s> <red> <ir> <green> <bpm>
        if len(parts) == 6 and parts[0] == "PPG":
            float(parts[1]); int(parts[2]); int(parts[3]); int(parts[4]); float(parts[5])
            return "ppg", parts[1:]
        # <time_s> <pd0> <pd1> <norm>
        if len(parts) == 4:
            for p in parts:
                float(p)
            return "fluo", parts
    except ValueError:
        pass
    return None, line


class Recorder:
    def __init__(self, out_dir, session):
        self.out_dir = out_dir
        self.session = session
        self.files = {}
        self.writers = {}
        self.counts = {kind: 0 for kind in STREAMS}
        self.unrecognised = 0
        self.last_bpm = None
        self.log_file = None

    def _writer(self, kind):
        if kind not in self.writers:
            suffix, header = STREAMS[kind]
            path = self.out_dir / f"{self.session}_{suffix}.csv"
            f = open(path, "w", newline="")
            writer = csv.writer(f)
            writer.writerow(header)
            self.files[kind] = f
            self.writers[kind] = writer
            print(f"\nWriting {path}")
        return self.writers[kind]

    def _log(self, stamp, message):
        if self.log_file is None:
            self.log_file = open(self.out_dir / f"{self.session}_log.txt", "w")
        self.log_file.write(f"{stamp}  {message}\n")
        print(f"\n[board] {message}")

    def handle(self, line, stamp):
        if not line:
            return
        kind, values = parse_line(line)
        if kind in STREAMS:
            self._writer(kind).writerow([stamp, *values])
            self.counts[kind] += 1
            if kind == "ppg":
                self.last_bpm = values[-1]
        elif kind == "status":
            self._log(stamp, values)
        else:
            self.unrecognised += 1

    def flush(self):
        for f in self.files.values():
            f.flush()
        if self.log_file:
            self.log_file.flush()

    def close(self):
        for f in self.files.values():
            f.close()
        if self.log_file:
            self.log_file.close()


def find_port():
    ports = list(list_ports.comports())
    nanos = [p for p in ports if p.vid == NANO_ESP32_VID and p.pid == NANO_ESP32_PID]
    if len(nanos) == 1:
        return nanos[0].device

    if len(nanos) > 1:
        print("More than one Nano ESP32 found:")
        candidates = nanos
    else:
        print("No Nano ESP32 found. Available serial ports:")
        candidates = ports
    for p in candidates:
        print(f"  {p.device}  ({p.description})")
    sys.exit("Choose one with --port")


def main():
    parser = argparse.ArgumentParser(description="Record the board's serial output to CSV files.")
    parser.add_argument("--port", help="serial port (default: auto-detect the Nano ESP32)")
    parser.add_argument("--baud", type=int, default=115200, help="baud rate (ignored by the Nano's native USB)")
    parser.add_argument("--duration", type=float, help="stop after this many seconds (default: until Ctrl+C)")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT_DIR, help=f"output folder (default: {DEFAULT_OUT_DIR})")
    args = parser.parse_args()

    port = args.port or find_port()
    args.out.mkdir(parents=True, exist_ok=True)
    session = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")

    try:
        ser = serial.Serial(port, args.baud, timeout=0.5)
    except serial.SerialException as e:
        sys.exit(f"Could not open {port}: {e}\nIs the PlatformIO serial monitor still open?")

    recorder = Recorder(args.out, session)
    print(f"Recording from {port} into {args.out}  (Ctrl+C to stop)")

    start = time.monotonic()
    last_flush = start
    try:
        with ser:
            ser.reset_input_buffer()
            ser.readline()  # drop a possibly half-received first line

            while True:
                raw = ser.readline()
                if raw:
                    stamp = timestamp_now()
                    recorder.handle(raw.decode("utf-8", errors="replace").strip(), stamp)

                now = time.monotonic()
                if now - last_flush >= 1.0:
                    recorder.flush()
                    last_flush = now
                    hr = f" | HR {recorder.last_bpm} bpm" if recorder.last_bpm not in (None, "0.0") else ""
                    print(f"\r{now - start:7.0f} s | PPG rows {recorder.counts['ppg']} | "
                          f"fluorescence rows {recorder.counts['fluo']}{hr}   ", end="", flush=True)

                if args.duration and now - start >= args.duration:
                    break
    except KeyboardInterrupt:
        pass
    except serial.SerialException as e:
        print(f"\nSerial connection lost: {e}")
    finally:
        recorder.close()

    print(f"\nStopped. Saved {recorder.counts['ppg']} PPG rows and "
          f"{recorder.counts['fluo']} fluorescence rows to {args.out}")
    if recorder.unrecognised:
        print(f"({recorder.unrecognised} unrecognised lines were skipped)")


if __name__ == "__main__":
    main()
