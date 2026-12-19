"""Minimal Modbus/TCP client (stdlib only) used by SCADA, HMI and Historian."""
import socket, struct

def _recvn(s, n):
    b = b""
    while len(b) < n:
        c = s.recv(n - len(b))
        if not c:
            raise ConnectionError("connection closed")
        b += c
    return b

def _request(host, unit, pdu, port=502, timeout=2.0):
    with socket.create_connection((host, port), timeout=timeout) as s:
        s.settimeout(timeout)
        s.sendall(struct.pack(">HHHB", 1, 0, len(pdu) + 1, unit) + pdu)
        _, _, length, _ = struct.unpack(">HHHB", _recvn(s, 7))
        body = _recvn(s, length - 1)
    if body[0] & 0x80:
        raise RuntimeError("Modbus exception code %d" % body[1])
    return body

def read_holding(host, start=0, count=6, unit=1, **kw):
    body = _request(host, unit, struct.pack(">BHH", 3, start, count), **kw)
    return list(struct.unpack(">%dH" % (body[1] // 2), body[2:2 + body[1]]))

def write_register(host, addr, value, unit=1, **kw):
    _request(host, unit, struct.pack(">BHH", 6, addr, value), **kw)

REG_NAMES = ["temperature_x10", "pressure_kpa", "motor_rpm", "produced_units", "status", "setpoint_x10"]
