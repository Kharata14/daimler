#!/usr/bin/env python3
"""One dev server of yours, for your phone on the same Wi-Fi (services/Dev.qml, "On your phone").

    devshare.py PORT         prints JSON lines: {"url": ...} when it's ready (the link for the QR code),
                             {"open": ip} when a device opens it, {"end": why} before it stops, {"error": why}

Only a device that opened the link in the QR code gets in: the link holds a random key, made new each time;
anyone else on the Wi-Fi gets "not allowed". The dev server itself keeps listening only on this computer: requests
are passed on to it as if they came from here. Stops when Daimler ends it, when the dev server stops, when this
computer changes networks, or after 2 hours without use. The connection is plain http, like the dev server's.
"""
import asyncio, json, os, re, secrets, socket, ssl, subprocess, sys, time

IDLE = 7200
KEY = secrets.token_urlsafe(12)
allowed, used = set(), time.time()


def say(**k):
    print(json.dumps(k), flush=True)


def lan_ip():
    """This computer's address on the Wi-Fi or cable (not a VPN's or a container's)."""
    try:
        rt = json.loads(subprocess.run(["ip", "-j", "-4", "route", "show", "default"], capture_output=True, text=True, timeout=4).stdout or "[]")
        for r in sorted(rt, key=lambda r: r.get("metric", 0)):
            dev = r.get("dev", "")
            if not os.path.exists(f"/sys/class/net/{dev}/device"):      # only real network cards have one
                continue
            ad = json.loads(subprocess.run(["ip", "-j", "-4", "addr", "show", "dev", dev], capture_output=True, text=True, timeout=4).stdout or "[]")
            for a in ad:
                for i in a.get("addr_info", []):
                    if i.get("scope") == "global":
                        return i["local"]
    except (OSError, ValueError, subprocess.SubprocessError):
        pass
    return ""


def wanted_ports():
    """With ufw on, a new port would be closed: the phone link's range (KDE Connect's 1714-1764) is open if you
    let it through; the middle of it is never used by KDE Connect. Without a firewall: any free port."""
    try:
        on = re.search(r"^ENABLED=yes", open("/etc/ufw/ufw.conf").read(), re.M) is not None
        rules = open("/etc/ufw/user.rules").read()
    except OSError:
        return [0], False
    if not on:
        return [0], False
    if re.search(r"--dports 1714:1764 -j ACCEPT", rules) and re.search(r"allow (tcp|any) 1714:1764", rules):
        return list(range(1722, 1736)), False
    return [0], True


async def upstream(port, tls):
    err = None
    for host in ("127.0.0.1", "::1"):
        try:
            return await asyncio.wait_for(asyncio.open_connection(host, port, ssl=tls), 5)
        except (OSError, asyncio.TimeoutError, ssl.SSLError) as e:
            err = e
    raise err or OSError()


async def head(r):
    try:
        return await asyncio.wait_for(r.readuntil(b"\r\n\r\n"), 30)
    except (asyncio.IncompleteReadError, asyncio.LimitOverrunError, asyncio.TimeoutError, OSError):
        return b""


async def pipe(r, w):
    global used
    try:
        while True:
            b = await r.read(65536)
            if not b:
                break
            used = time.time()
            w.write(b)
            await w.drain()
    except (OSError, ssl.SSLError):
        pass
    try:
        if w.can_write_eof():
            w.write_eof()
    except (OSError, RuntimeError):
        pass


def answer(code, body, extra=""):
    b = body.encode()
    return (f"HTTP/1.1 {code}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {len(b)}\r\n{extra}Cache-Control: no-store\r\n"
            "Connection: close\r\n\r\n").encode() + b


PAGE = ("<!doctype html><meta name=viewport content='width=device-width'><title>Daimler</title>"
        "<body style='font:17px system-ui;margin:18vh auto;max-width:20em;text-align:center;color:#555'><p>%s")


async def client(r, w, port, tls, me):
    global used
    ip = w.get_extra_info("peername")[0]
    uw = None
    try:
        h = await head(r)
        m = re.match(rb"([A-Z]+) (\S+) HTTP/1\.[01]\r\n", h)
        if not m:
            return
        path = m.group(2).decode("latin1")
        if secrets.compare_digest(path.split("?")[0].encode(), ("/daimler-" + KEY).encode()):
            if ip not in allowed:
                allowed.add(ip)
                say(open=ip)
            used = time.time()
            w.write(answer("302 Found", "", "Location: /\r\n"))
            return
        if ip not in allowed:
            w.write(answer("403 Forbidden", PAGE % "Not allowed. Scan the QR code on the computer to open this."))
            return
        used = time.time()
        # one request per connection, as if it came from this computer
        lines, up = h[:-4].split(b"\r\n"), re.search(rb"\r\nupgrade:", h, re.I) is not None
        here, there = me.encode(), f"localhost:{port}".encode()
        sch = b"https://" if tls else b"http://"
        out = [lines[0]]
        for ln in lines[1:]:
            k = ln.split(b":", 1)[0].strip().lower()
            if k == b"host":
                ln = b"Host: " + there
            elif k in (b"origin", b"referer"):
                ln = ln.replace(b"http://" + here, sch + there)
            elif k == b"connection" and not up:
                continue
            out.append(ln)
        if not up:
            out.append(b"Connection: close")
        try:
            ur, uw = await upstream(port, tls)
        except (OSError, asyncio.TimeoutError, ssl.SSLError):
            w.write(answer("502 Bad Gateway", PAGE % f"localhost:{port} isn't answering."))
            return
        uw.write(b"\r\n".join(out) + b"\r\n\r\n")
        send = asyncio.create_task(pipe(r, uw))
        while True:                            # (100 Continue, 103 Early Hints come before the answer)
            rh = await head(ur)
            if re.match(rb"HTTP/1\.[01] 1(?!01)\d\d", rh):
                w.write(rh)
                continue
            break
        if rh:
            rh = re.sub(rb"(\r\nlocation: *)https?://(localhost|127\.0\.0\.1):%d(?=[/\r?#])" % port, rb"\1http://" + here, rh, flags=re.I)
            if not up:
                rh = re.sub(rb"\r\n(connection|keep-alive):[^\r]*", b"", rh, flags=re.I)[:-2] + b"Connection: close\r\n\r\n"
            w.write(rh)
            await pipe(ur, w)
        send.cancel()
    except (OSError, ssl.SSLError):
        pass
    finally:
        for x in (w, uw):
            if x:
                try:
                    x.close()
                except (OSError, RuntimeError):
                    pass


async def main(port):
    ip = lan_ip()
    if not ip:
        return say(error="Not on a Wi-Fi or network the phone could reach")
    # https dev servers (dotnet's) speak TLS with a certificate of their own; it's this computer, so that's fine
    tls = ssl.create_default_context()
    tls.check_hostname, tls.verify_mode = False, ssl.CERT_NONE
    try:
        _, x = await upstream(port, tls)
        x.close()
    except (OSError, asyncio.TimeoutError):
        tls = None
        try:
            _, x = await upstream(port, None)
            x.close()
        except (OSError, asyncio.TimeoutError):
            return say(error=f"localhost:{port} isn't answering")
    ports, closed = wanted_ports()
    srv, me = None, ""
    for p in ports:
        try:
            s = socket.create_server((ip, p))
        except OSError:
            continue
        me = f"{ip}:{s.getsockname()[1]}"
        srv = await asyncio.start_server(lambda r, w: client(r, w, port, tls, me), sock=s, limit=262144)
        break
    if not srv:
        return say(error="No free port for the phone")
    say(url=f"http://{me}/daimler-{KEY}", firewall=closed)
    miss = 0
    while True:
        await asyncio.sleep(5)
        if time.time() - used > IDLE:
            return say(end="Not used for 2 hours")
        if lan_ip() != ip:
            return say(end="This computer changed networks")
        try:
            _, x = await upstream(port, None)
            x.close()
            miss = 0
        except (OSError, asyncio.TimeoutError):
            miss += 1
            if miss >= 3:                      # (a restart of the dev server takes a moment)
                return say(end=f"localhost:{port} stopped")


if __name__ == "__main__":
    if len(sys.argv) != 2 or not sys.argv[1].isdigit():
        sys.exit(2)
    try:
        asyncio.run(main(int(sys.argv[1])))
    except KeyboardInterrupt:
        pass
