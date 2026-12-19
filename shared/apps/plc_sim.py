#!/usr/bin/env python3
"""PLC simulator: Modbus/TCP server on port 502 (function codes 3, 4, 6, 16).
Holding registers: 0 temperature*10, 1 pressure kPa, 2 motor rpm, 3 produced units,
4 status (1=RUN), 5 temperature setpoint*10 (writable by Engineering), 6.. spare."""
import math, random, socketserver, struct, sys, threading, time

NAME = sys.argv[1] if len(sys.argv) > 1 else "PLC"
regs = [0] * 32
regs[4], regs[5] = 1, 650
lock = threading.Lock()

def physics():
    t0 = time.time()
    while True:
        t = time.time() - t0
        with lock:
            sp = regs[5]
            regs[0] = max(0, int(sp + 15 * math.sin(t / 7) + random.randint(-4, 4)))
            regs[1] = 300 + int(20 * math.sin(t / 5)) + random.randint(-3, 3)
            regs[2] = 1450 + random.randint(-15, 15) if regs[4] == 1 else 0
            if regs[4] == 1:
                regs[3] = (regs[3] + 1) & 0xFFFF
        time.sleep(1)

class Handler(socketserver.BaseRequestHandler):
    def handle(self):
        s = self.request
        while True:
            hdr = s.recv(7)
            if len(hdr) < 7:
                return
            tid, pid, length, unit = struct.unpack(">HHHB", hdr)
            pdu = s.recv(length - 1)
            fc = pdu[0]
            try:
                if fc in (3, 4):
                    start, count = struct.unpack(">HH", pdu[1:5])
                    with lock:
                        vals = regs[start:start + count]
                    if len(vals) != count:
                        raise IndexError
                    resp = struct.pack(">BB", fc, 2 * count) + struct.pack(">%dH" % count, *vals)
                elif fc == 6:
                    addr, val = struct.unpack(">HH", pdu[1:5])
                    with lock:
                        regs[addr] = val
                    print(time.strftime("%F %T"), NAME, "WRITE reg", addr, "=", val, "from", self.client_address[0], flush=True)
                    resp = pdu[:5]
                elif fc == 16:
                    addr, count, _ = struct.unpack(">HHB", pdu[1:6])
                    vals = struct.unpack(">%dH" % count, pdu[6:6 + 2 * count])
                    with lock:
                        regs[addr:addr + count] = vals
                    print(time.strftime("%F %T"), NAME, "WRITE regs", addr, list(vals), "from", self.client_address[0], flush=True)
                    resp = pdu[:5]
                else:
                    resp = struct.pack(">BB", fc | 0x80, 1)
            except (IndexError, struct.error):
                resp = struct.pack(">BB", fc | 0x80, 2)
            s.sendall(struct.pack(">HHHB", tid, 0, len(resp) + 1, unit) + resp)

class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True

threading.Thread(target=physics, daemon=True).start()
print(time.strftime("%F %T"), NAME, "Modbus/TCP server listening on :502", flush=True)
Server(("0.0.0.0", 502), Handler).serve_forever()
