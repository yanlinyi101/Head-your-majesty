"""Manual WebRTC signaling for a small group of trusted testers."""
import base64
import gzip
import ipaddress
import json
import re
import time
import zlib

STUN = "stun:stun.cloudflare.com:3478"
REPLY_SECONDS = 120


def public_candidate(line):
    fields = line.split()
    if len(fields) < 8 or fields[2].lower() != "udp" or fields[7] not in ("host", "srflx"):
        return False
    try:
        address = ipaddress.ip_address(fields[4])
        return (address.is_global and not address.is_multicast and "%" not in fields[4]
                and 1024 <= int(fields[5]) <= 65535)
    except ValueError:
        return False


def decode_request(code):
    try:
        if not isinstance(code, str) or len(code) > 24576:
            raise ValueError
        code = "".join(code.split())
        if not re.fullmatch(r"HYM1\.[\w-]+", code, re.ASCII):
            raise ValueError
        packed = base64.urlsafe_b64decode(code[5:] + "===")
        unzip = zlib.decompressobj(16 + zlib.MAX_WBITS)
        raw = unzip.decompress(packed, 32769)
        if not unzip.eof or unzip.unused_data or len(raw) > 32768:
            raise ValueError
        data = json.loads(raw.decode("utf-8"))
        if (not isinstance(data, dict) or type(data.get("created")) is not int
                or not re.fullmatch("[a-f0-9]{32}", data.get("id", ""))
                or not isinstance(data.get("sdp"), str)):
            raise ValueError
    except (TypeError, ValueError, zlib.error, RecursionError):
        raise ValueError("请求码无效，请粘贴玩家复制的完整 HYM1 请求码") from None

    if not -60000 <= int(time.time() * 1000) - data["created"] <= 300000:
        raise ValueError("请求已过期或设备时间不准，请校准时间后重新生成")
    # Do not let the pasted offer initiate ICE checks to private network hosts.
    # Keep trickle ICE open until the player pastes the reply. A browser on
    # the same LAN can still connect via its own incoming authenticated check.
    lines = []
    candidates = 0
    for line in data["sdp"].splitlines():
        if line == "a=end-of-candidates":
            continue
        if line.startswith("a=candidate:"):
            if not public_candidate(line):
                continue
            candidates += 1
        lines.append(line)
    if candidates > 24 or sum(s.startswith("m=") for s in lines) != 3:
        raise ValueError("请求中的音视频信息异常，请重新生成")
    return data["id"], "\r\n".join(lines) + "\r\n"


def encode_answer(request_id, seat, sdp):
    message = json.dumps({"id": request_id, "seat": seat, "sdp": sdp}, separators=(",", ":"))
    code = base64.urlsafe_b64encode(gzip.compress(message.encode())).decode().rstrip("=")
    public = any(public_candidate(line) for line in sdp.splitlines() if line.startswith("a=candidate:"))
    return {"reply": "HYM2." + code, "public": public}
