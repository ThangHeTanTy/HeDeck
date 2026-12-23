"""HeDeck Agent — chạy nền trên thiết bị Windows, nhận lệnh từ điện thoại.

Chạy:  python agent.py
Quét lại danh sách app:  python agent.py --rescan
"""

import argparse
import asyncio
import base64
import hashlib
import hmac
import json
import os
import secrets
import socket
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import websockets

import app_volume
import blobs
import catalog
import perf
import instance
import firewall
import power
import remote
import remote_input
import actions
import now_playing
import obs
import plugins
import parsec_vdd
import screen
import sources
import system_ctl
import security
import updater
import web_ui
import win_control
import win_events
import ws_frames

PORT = 8787
SERVICE_TYPE = "_hedeck._tcp.local."
STATE_FILE = catalog.CONFIG_DIR / "agent.json"
PAIR_WINDOW = 300          # mã ghép cặp sống 5 phút
STATUS_INTERVAL = 1.5      # giây
STATUS_RESEND = 15         # trạng thái không đổi vẫn gửi lại sau ngần này giây
UPDATE_INTERVAL = 12 * 3600  # hỏi GitHub bản mới mỗi 12 giờ
ALLOW_MACROS = True        # đặt False nếu không muốn điện thoại gõ phím vào máy
# Tăng mỗi khi giao thức với app thay đổi. App so số này để báo người dùng
# chạy lại agent sau khi cập nhật code — pull code xong mà quên tắt cửa sổ
# agent cũ thì nó vẫn chạy bản cũ, mọi tính năng mới im lặng không hoạt động.
AGENT_VERSION = 13

# Lệnh có thể chạy lâu (bước chờ, chờ người gõ phím): chạy nền.
SLOW_COMMANDS = {"macro", "macro_record", "plugin_run", "plugin_state", "obs"}
# đặt False nếu không muốn điện thoại điều khiển chuột và gõ phím từ xa
ALLOW_REMOTE_INPUT = True
ALLOW_POWER = True         # đặt False nếu không muốn điện thoại tắt/ngủ máy
# đặt False nếu không muốn điện thoại xem màn hình (hiện sau touchpad)
ALLOW_SCREEN_VIEW = True

log = lambda *a: print(time.strftime("[%H:%M:%S]"), *a, flush=True)


# --------------------------------------------------------------------------
# Trạng thái bền vững: token của các thiết bị đã ghép cặp
# --------------------------------------------------------------------------

def load_state():
    if STATE_FILE.exists():
        try:
            return json.loads(STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"devices": {}}


def save_state(state):
    catalog.CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, indent=2), encoding="utf-8")


def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        return s.getsockname()[0]
    except Exception:
        return "127.0.0.1"
    finally:
        s.close()


class Agent:
    def __init__(self, rescan=False):
        self.state = load_state()
        self.guard = security.Guard(log=log)
        self._rescan_on_start = rescan
        # Chưa quét vội. Quét icon 63 app mất hàng chục giây tới vài phút, mà
        # trong lúc đó cổng phải mở sẵn để điện thoại kết nối được ngay.
        self.apps = []
        self.by_id = {}
        self.catalog_ready = False
        self.clients = set()          # websocket đã xác thực
        # Trạng thái gửi lần cuối cho từng điện thoại: (tin, lúc gửi). Giống
        # hệt lần trước thì thôi — trước đây mỗi 1,5 giây lại gửi một lần, và
        # điện thoại vẽ lại cả màn hình dù không có gì đổi.
        self._status_sent = {}
        self._status_wake = None      # có gì vừa đổi thì đánh thức vòng đo
        self._status_timer = None
        self._status_at = 0.0
        # App bản mới nhận mã icon rồi chỉ xin icon còn thiếu.
        self._icon_keys = {}          # id app -> mã icon
        self._icons = {}              # mã icon -> PNG (base64)
        self._keyed_ws = set()
        self.blobs = blobs.Blobs(catalog.CONFIG_DIR / "anh")
        self._volume_watch = set()    # app_id có ô âm lượng trên deck
        self._scan_pool = ThreadPoolExecutor(
            max_workers=1, thread_name_prefix="hedeck-scan")
        self.pair_code = f"{secrets.randbelow(1000000):06d}"
        self.pair_until = time.time() + PAIR_WINDOW
        self.host_name = socket.gethostname()
        # Địa chỉ MAC và broadcast để điện thoại bật máy bằng Wake-on-LAN.
        self.wol = {}
        # Thứ tự xuất hiện của từng cửa sổ, để số 1, 2, 3... trên ô không
        # nhảy lung tung mỗi lần Windows đổi thứ tự xếp chồng.
        self._win_seq = {}
        self._next_seq = 0
        # "Thêm từ cửa sổ đang mở": mã ngắn -> chương trình. Điện thoại chỉ
        # gửi lại mã, không bao giờ gửi đường dẫn.
        self._running = {}
        self._icon_cache = {}
        # Điện thoại đang mở tab Hiệu năng. Không ai xem thì không đo, để
        # agent không tốn chút CPU nào của game.
        self._perf_watchers = set()
        # Điện thoại muốn biết bài đang phát (màn hình chờ): ws -> lần gửi
        # cuối, để chỉ gửi khi có gì đổi.
        self._np_watchers = {}
        self._np_kick = None
        self._np_pool = None
        # Ô hệ thống (mic, loa, độ sáng, sáng/tối): ws -> lần gửi cuối.
        self._sys_watchers = {}
        self._sys_kick = None
        self._sys_bright = None
        self._sys_bright_at = 0.0
        # OBS: kết nối tới OBS trên máy này, đẩy trạng thái cho điện thoại.
        self._obs_watchers = set()
        self.obs = obs.ObsClient(on_change=self._obs_changed, log=log)
        cfg = self.state.get("obs") or {}
        self.obs.configure(cfg.get("host"), cfg.get("port"),
                           cfg.get("password", ""))
        # Plugin Python trong thư mục plugins.
        self.plugins = plugins.Plugins(log=log).load()
        self._plugin_state_busy = set()   # ws đang được hỏi trạng thái plugin
        self._perf = None
        # Bản mới trên GitHub, None nếu đang là bản mới nhất.
        self.update = None
        # Chạy có cửa sổ và icon ở khay (tray_ui) thay vì cửa sổ lệnh.
        self.gui = False
        # Bản web cho iPhone/iPad/trình duyệt, phục vụ trên cùng cổng.
        self.web = web_ui.WebFiles(log=log)
        # Điện thoại nào đang nói chuyện qua kết nối nào (để biết ai là trạm
        # bật máy, ai đang xem màn hình).
        self._ws_device = {}
        # Xem màn hình: dấu vân tay khung trước của từng kết nối, để không gửi
        # lại ảnh giống hệt; và ai đang xem, để báo trong log một lần.
        self._screen_last = {}
        self._screen_busy = set()
        # Điện thoại xin luồng con trỏ riêng: ws -> nguồn đang xem.
        self._cursor_ws = {}
        # Màn hình mở rộng thật (Parsec VDD): số thứ tự màn hình đang cắm, kết
        # nối đang dùng nó, và hẹn giờ rút ra khi không còn ai dùng.
        self.vdd = parsec_vdd.Vdd()
        self._vdd_idx = None
        self._vdd_ws = None
        self._vdd_unplug = None
        self._vdd_lock = asyncio.Lock()
        # Khoá chung cho lệnh bật máy qua trạm (điện thoại deck ở nhà). Agent
        # trao cho mọi điện thoại đã ghép; trạm chỉ làm theo lệnh ký bằng khoá
        # này, nên người lạ trong mạng không bật máy hộ được.
        if not self.state.get("wake_key"):
            self.state["wake_key"] = base64.b64encode(
                secrets.token_bytes(32)).decode()
            save_state(self.state)
        self.loop = None

    # -- tiện ích ---------------------------------------------------------

    async def run_blocking(self, fn, *args, **kwargs):
        return await self.loop.run_in_executor(None, lambda: fn(*args, **kwargs))

    async def run_scan(self, fn, *args):
        """Chạy việc quét ở luồng riêng của nó.

        Dùng chung luồng với vòng đo trạng thái thì quét dễ bị xếp hàng phía
        sau và trông như treo. Một luồng riêng bảo đảm quét luôn chạy được.
        """
        return await self.loop.run_in_executor(self._scan_pool, lambda: fn(*args))

    def _set_apps(self, apps):
        self.apps = apps
        self.by_id = {a["id"]: a for a in apps}
        self._icon_keys = {a["id"]: catalog.icon_key(a) for a in apps}
        self._icons = {self._icon_keys[a["id"]]: a["icon"]
                       for a in apps if a.get("icon")}
        self.catalog_ready = True

    def catalog_message(self, ws):
        """Danh sách app cho một điện thoại: app bản mới chỉ cần mã icon."""
        keys = self._icon_keys if ws in self._keyed_ws else None
        return {"t": "catalog", "apps": catalog.public_view(self.apps, keys)}

    async def broadcast_catalog(self):
        packed = {}
        for ws in list(self.clients):
            keyed = ws in self._keyed_ws
            if keyed not in packed:
                packed[keyed] = json.dumps(self.catalog_message(ws))
            try:
                await ws.send(packed[keyed])
            except Exception:
                self.clients.discard(ws)

    async def send_icons(self, ws, keys):
        """Gửi các icon điện thoại còn thiếu, gói nhị phân từng đợt nhỏ để
        ô nào có icon trước thì hiện trước."""
        batch, size = [], 0
        try:
            for key in keys:
                raw = base64.b64decode(self._icons.get(key, ""))
                batch.append(key.encode() + len(raw).to_bytes(4, "big") + raw)
                size += len(raw)
                if size >= 192 * 1024:
                    await ws.send(b"HDI1" + b"".join(batch))
                    batch, size = [], 0
            if batch:
                await ws.send(b"HDI1" + b"".join(batch))
        except websockets.ConnectionClosed:
            pass    # điện thoại vừa ngắt; lần sau nối lại nó xin tiếp

    async def load_catalog(self, rescan=False):
        """Hai chặng: gửi danh sách app ngay, icon bổ sung sau.

        Quét tên app mất khoảng một giây; trích icon mới là phần mất hàng chục
        giây tới vài phút. Tách ra để điện thoại dùng được ngay thay vì chờ.
        """
        self.catalog_ready = False
        log("Bắt đầu dựng danh mục ứng dụng...")

        # Đồng hồ canh chừng: quét quá lâu thì nói ra, đừng im lặng.
        async def watchdog():
            waited = 0
            while not self.catalog_ready:
                await asyncio.sleep(15)
                waited += 15
                if not self.catalog_ready:
                    log(f"Vẫn đang quét danh mục ({waited}s)...")

        watcher = self.loop.create_task(watchdog())

        try:
            apps = await asyncio.wait_for(
                self.run_scan(catalog.load, rescan or self._rescan_on_start),
                timeout=180,
            )
        except asyncio.TimeoutError:
            log("Quét danh sách quá 3 phút, bỏ qua. Chạy kiem_tra_quet.py "
                "để xem tắc ở đâu.")
            apps = self.apps or []
        except Exception as exc:
            import traceback
            log(f"LỖI khi quét danh sách: {exc}")
            traceback.print_exc()
            apps = self.apps or []
        finally:
            self._rescan_on_start = False
            watcher.cancel()

        # Chặng 1 — danh sách đã dùng được, mở khoá ngay.
        self._set_apps(apps)
        log(f"Danh sách sẵn sàng: {len(apps)} ứng dụng")
        await self.broadcast_catalog()
        if not apps:
            log("Danh mục trống. Thử: python agent.py --rescan")
            return

        # Chặng 2 — icon, chạy tiếp ở nền.
        missing = [a for a in apps if not a.get("icon")]
        if not missing:
            return
        log(f"Đang lấy icon cho {len(missing)} ứng dụng...")
        try:
            got = await self.run_scan(catalog.attach_icons, apps)
        except Exception as exc:
            import traceback
            log(f"LỖI khi lấy icon: {exc}")
            traceback.print_exc()
            return

        try:
            await self.run_scan(catalog.save, apps)
        except Exception as exc:
            log(f"Không lưu được danh mục: {exc}")

        self._set_apps(apps)
        log(f"Đã lấy {got}/{len(apps)} icon")
        await self.broadcast_catalog()

    def _spawn(self, coro):
        """Chạy nền nhưng không nuốt lỗi — task chết lặng lẽ rất khó lần ra."""
        task = self.loop.create_task(coro)
        task.add_done_callback(self._report_task)
        return task

    @staticmethod
    def _report_task(task):
        if task.cancelled():
            return
        exc = task.exception()
        if exc:
            import traceback
            log(f"LỖI ở tác vụ nền: {exc}")
            traceback.print_exception(type(exc), exc, exc.__traceback__)

    def new_pair_code(self, announce=True):
        self.pair_code = f"{secrets.randbelow(1000000):06d}"
        self.pair_until = time.time() + PAIR_WINDOW
        if announce:
            log(f"Mã ghép cặp mới: {self.pair_code} — còn hiệu lực 5 phút")
        return self.pair_code

    @property
    def code_expired(self):
        return time.time() > self.pair_until

    def code_status(self):
        if self.code_expired:
            return ("đã hết hạn — bấm Mã mới" if self.gui
                    else "đã hết hạn — nhấn Enter để lấy mã mới")
        left = int(self.pair_until - time.time())
        return f"còn {left // 60}p{left % 60:02d}s"

    def print_banner(self, ip, port):
        """In lại bảng thông tin, dùng cả lúc khởi động lẫn khi làm mới mã."""
        st = self.guard.status()
        lines = [
            f"HeDeck Agent v{AGENT_VERSION} · {self.host_name}",
            f"Phiên bản: {updater.VERSION or ('bản tự đóng gói' if updater.FROZEN else 'chạy từ mã nguồn')}",
            f"Địa chỉ  : ws://{ip}:{port}",
            f"Mã ghép  : {self.pair_code}  ({self.code_status()})",
            f"Ứng dụng : {len(self.apps) if self.catalog_ready else 'đang quét…'}"
            f"  (danh mục v{catalog.CATALOG_VERSION})",
            f"Bảo vệ   : chỉ mạng nội bộ · chữ ký Ed25519 · "
            f"{st['banned']} IP bị chặn",
            f"Điện thoại: {len(self.state['devices'])} đã ghép cặp",
            f"Bật từ xa: {power.describe(self.wol)}",
            f"Từ xa    : {remote.describe()}",
            f"Trạm bật : {self.relay_status()}",
            "Bản web  : " + (web_ui.page_url(ip, port) if self.web.available
                              else "chưa build (chạy BUILD_WEB.bat)"),
        ]
        width = max(len(line) for line in lines) + 4
        print()
        print("  ┌" + "─" * width + "┐")
        for line in lines:
            pad = width - len(line) - 3
            print(f"  │  {line}" + " " * pad + "│")
        print("  └" + "─" * width + "┘")
        for warning in self.wol.get("warnings", []):
            print(f"  [!] {warning}")
        if remote.tailscale_ip() and not firewall.rule_exists():
            print("  [!] Tường lửa Windows đang chặn kết nối qua Tailscale. "
                  "Chạy MO_TAILSCALE.bat (hoặc bấm nút trên cửa sổ HeDeck).")
        self.print_update()
        if not self.gui:
            print("  Enter: mã mới · U: gỡ chặn IP · D: xoá điện thoại đã ghép · "
                  + ("C: cập nhật · " if updater.can_self_update(self.update)
                     else "")
                  + "Ctrl+C: thoát\n")

    def print_update(self):
        info = self.update
        if not info:
            return
        print(f"  [↑] Có bản mới {info['version']} trên GitHub:")
        for line in updater.short_notes(info["notes"]):
            print(f"        {line}")
        if updater.can_self_update(info):
            print("      Bấm Cập nhật trong cửa sổ agent, agent tự mở lại sau đó."
                  if self.gui else
                  "      Gõ C rồi Enter để cập nhật, agent tự mở lại sau đó.")
        elif updater.FROZEN:
            print(f"      Tải tại: {info['page']}")
        else:
            print("      Đang chạy từ mã nguồn: chạy git pull rồi mở lại "
                  "run_agent.bat.")

    async def watch_console(self, ip, port):
        """Nhấn Enter trong cửa sổ agent là có mã mới, khỏi phải khởi động lại."""
        while True:
            try:
                line = await self.loop.run_in_executor(None, sys.stdin.readline)
            except Exception:
                return  # chạy dạng .exe không có console thì thôi
            if not line:
                return
            command = line.strip().lower()
            if command == "u":
                self.guard.unban_all()
            elif command == "c":
                if not updater.can_self_update(self.update):
                    log("Không có bản mới để cập nhật.")
                    continue
                await self.self_update()
                continue  # cập nhật hỏng thì vẫn chạy tiếp bản cũ
            elif command == "d":
                self.forget_devices()
            else:
                self.new_pair_code(announce=False)
            self.print_banner(ip, port)

    def forget_devices(self):
        count = len(self.state["devices"])
        self.state["devices"] = {}
        save_state(self.state)
        log(f"Đã xoá {count} điện thoại đã ghép cặp. "
            "Hãy ghép cặp lại từ điện thoại.")

    def session_info(self):
        """Thông tin cho điện thoại dùng khi ra khỏi mạng nhà: địa chỉ
        Tailscale của máy này, trạm bật máy, và khoá ký lệnh bật máy."""
        relay = self.state.get("wake_relay") or {}
        return {
            "remote": {"ip": remote.tailscale_ip()},
            "relay": {k: relay[k] for k in ("ip", "port", "device", "name")
                      if k in relay},
            "wake_key": self.state["wake_key"],
        }

    def latest_backup(self, name):
        """Bản sao bố cục mới nhất của điện thoại cùng tên, None nếu không có."""
        best = None
        for dev in self.state["devices"].values():
            if dev.get("name") == name and dev.get("backup"):
                if best is None or dev.get("backup_at", 0) > best.get("backup_at", 0):
                    best = dev
        return best["backup"] if best else None

    def relay_status(self):
        relay = self.state.get("wake_relay")
        if not relay:
            return "chưa có — bật trên điện thoại deck để ở nhà"
        return f"{relay.get('name', 'điện thoại')} ({relay.get('ip')})"

    async def push_session(self):
        msg = json.dumps({"t": "session", **self.session_info()})
        for ws in list(self.clients):
            try:
                await ws.send(msg)
            except Exception:
                pass

    async def send_screen(self, ws, level, zoom=1.0, source=None,
                          tiles=False, full=False):
        """Gửi một khung màn hình. Điện thoại nhận xong mới xin khung sau.

        source: nguồn của chế độ màn hình phụ (sources.parse), None là màn
        hình chính như touchpad. tiles: điện thoại ghép được mảnh, chỉ gửi
        phần đổi. full: điện thoại mất ảnh nền, gửi lại cả ảnh."""
        if ws in self._screen_busy:
            return
        self._screen_busy.add(ws)
        try:
            if ws not in self._screen_last:
                name = self.state["devices"].get(
                    self._ws_device.get(ws, ""), {}).get("name", "Điện thoại")
                log(f"{name} đang xem màn hình máy này.")
            state = None if full else self._screen_last.get(ws)
            packet, state = await self.run_blocking(
                screen.capture, level, zoom, state, source, tiles)
            # Nhớ vân tay, vùng cắt, các ô để lần sau chỉ gửi phần đổi, và
            # vùng phóng to đứng yên khi con trỏ chưa tới mép.
            self._screen_last[ws] = state
            await ws.send(packet)
        except websockets.ConnectionClosed:
            pass
        except LookupError as exc:
            # Cửa sổ đã đóng, màn hình ảo đã gỡ: báo để điện thoại chọn lại.
            try:
                await ws.send(json.dumps({"t": "screen_lost", "msg": str(exc)}))
            except Exception:
                pass
        except Exception as exc:
            log("Không chụp được màn hình:", exc)
        finally:
            self._screen_busy.discard(ws)

    async def cursor_loop(self, ws):
        """Gửi vị trí con trỏ 60 lần/giây (chỉ khi nó đổi) cho điện thoại đang
        xem màn hình: chuột mượt dù khung hình chưa kịp tới. Mỗi gói 9 byte."""
        last = None
        while ws in self._cursor_ws and ws in self.clients:
            try:
                pos = screen.cursor_in(self._cursor_ws[ws])
            except Exception:
                pos = None
            if pos is not None and pos != last:
                last = pos
                try:
                    await ws.send(screen.cursor_packet(*pos))
                except websockets.ConnectionClosed:
                    break
            await asyncio.sleep(1 / 60)
        self._cursor_ws.pop(ws, None)

    async def update_loop(self):
        """Hỏi GitHub bản mới lúc khởi động rồi cứ 12 giờ một lần.

        Chỉ báo trong cửa sổ agent; người dùng gõ C thì mới cài.
        """
        await asyncio.sleep(5)  # để bảng thông tin in xong trước
        while True:
            try:
                info = await self.run_blocking(updater.check)
            except Exception as exc:
                info = None
                log("Không kiểm tra được bản mới:", exc)
            if info and info != self.update:
                self.update = info
                print()
                self.print_update()
                print()
            await asyncio.sleep(UPDATE_INTERVAL)

    async def self_update(self):
        info = self.update
        log(f"Bắt đầu cập nhật lên {info['version']}...")
        try:
            await self.run_blocking(updater.install, info, log)
        except Exception as exc:
            log(f"Cập nhật thất bại: {exc}. Agent tiếp tục chạy bản cũ.")
            return
        log("Đã cài xong, đang mở lại agent...")
        updater.restart()

    def verify(self, ip, device_id, ts, nonce, sig, claimed_key=None):
        """Xác thực bằng chữ ký. Agent chỉ giữ khoá công khai của thiết bị.

        Trả về (ok, lý_do, mã_lỗi). `mã_lỗi` giúp app biết nên thử lại hay
        phải ghép cặp lại, thay vì đoán qua nội dung câu chữ.
        """
        dev = self.state["devices"].get(device_id)
        if not dev or not dev.get("pubkey"):
            return False, "Thiết bị chưa được ghép cặp", "unknown_device"
        if not security.Guard.fresh_timestamp(ts):
            return False, "Lệch giờ giữa hai máy quá 2 phút", "clock_skew"
        if not self.guard.fresh_nonce(str(nonce)):
            return False, "Yêu cầu bị lặp lại", "replay"

        stored = dev["pubkey"]

        # Điện thoại gửi kèm khoá đang dùng. Lệch với khoá đã lưu nghĩa là nó
        # đã sinh khoá mới — chuyện thường gặp sau khi cài lại app. Nói thẳng
        # ra để app đưa người dùng đi ghép cặp lại, thay vì thử lại vô ích.
        if claimed_key and claimed_key != stored:
            log(f"Khoá điện thoại đã đổi: đã lưu {security.fingerprint(stored)}, "
                f"máy gửi {security.fingerprint(claimed_key)}")
            return (False, "Khoá điện thoại đã thay đổi, cần ghép cặp lại",
                    "key_changed")

        message = f"{device_id}|{ts}|{nonce}".encode()
        if not security.verify_signature(stored, message, str(sig)):
            log(f"Chữ ký không khớp khoá {security.fingerprint(stored)} "
                f"(thiết bị {device_id}, ts={ts})")
            return False, "Chữ ký không hợp lệ", "bad_signature"
        return True, "", ""

    # -- vòng phát trạng thái --------------------------------------------

    def snapshot(self):
        """(trạng thái từng app, app đang ở trước).

        App đang ở trước dùng để điện thoại tự đổi trang như Stream Deck. Gửi
        mọi app khớp chứ không chỉ một: Chrome có thể khớp cả ô "Google
        Chrome" lẫn ô "Chrome - Công việc", trang nào gắn với cái nào cũng
        phải nhảy được.
        """
        if not self.catalog_ready:
            return {}, {"apps": [], "desk": False}
        out = {}
        want_volume = self._volume_watch
        # Một lượt duyệt cửa sổ cho tất cả app, thay vì một lượt mỗi app.
        table = win_control.window_table()
        fg = win_control.foreground()

        alive = {row[0] for row in table}
        for hwnd in list(self._win_seq):
            if hwnd not in alive:
                del self._win_seq[hwnd]
        for hwnd, _, _ in table:
            if hwnd not in self._win_seq:
                self._next_seq += 1
                self._win_seq[hwnd] = self._next_seq

        front = {"apps": [], "desk": win_control.is_desktop(fg)}

        for app in self.apps:
            procs, dirs = catalog.match_of(app)
            mine = win_control.windows_in(table, procs, dirs)
            if not mine:
                continue
            if fg in mine:
                front["apps"].append(app["id"])
            entry = {"running": True, "windows": len(mine)}
            # Từ hai cửa sổ trở lên mới cần danh sách để đánh số 1, 2, 3...
            if len(mine) >= 2:
                mine.sort(key=lambda h: self._win_seq.get(h, 0))
                entry["wins"] = [
                    {"h": h, "t": win_control.window_title(h)[:120],
                     "a": h == fg}
                    for h in mine
                ]
            # Chỉ hỏi âm lượng của app đang có ô âm lượng trên deck. Hỏi tất
            # cả mỗi giây rưỡi thì tốn vô ích.
            if app["id"] in want_volume:
                state = app_volume.get_state(app["exe"])
                if state:
                    entry["volume"], entry["muted"] = state
            out[app["id"]] = entry
        return out, front

    async def send_status(self, force=False):
        """Đo và gửi trạng thái cửa sổ. Chỉ gửi khi có gì đổi; force: gửi cả
        khi giống lần trước (điện thoại vừa đoán trước kết quả một cú bấm,
        đoán sai thì phải sửa lại được)."""
        if not self.clients:
            return
        try:
            apps, front = await self.run_blocking(self.snapshot)
        except Exception as exc:
            log("Lỗi lấy trạng thái:", exc)
            return
        msg = json.dumps({"t": "status", "apps": apps, "fg": front})
        now = time.monotonic()
        self._status_at = now
        dead = []
        for ws in list(self.clients):
            last, at = self._status_sent.get(ws, (None, 0.0))
            if not force and last == msg and now - at < STATUS_RESEND:
                continue
            try:
                await ws.send(msg)
                self._status_sent[ws] = (msg, now)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.clients.discard(ws)
            self._status_sent.pop(ws, None)

    async def status_loop(self):
        """Đo ngay khi Windows báo có cửa sổ đổi; không có gì thì vẫn đo theo
        nhịp, phòng khi sự kiện bị lỡ (và để cập nhật âm lượng từng app)."""
        self._status_wake = asyncio.Event()
        win_events.start(self.window_event, log)
        while True:
            try:
                await asyncio.wait_for(self._status_wake.wait(),
                                       STATUS_INTERVAL)
            except asyncio.TimeoutError:
                pass
            self._status_wake.clear()
            await self.send_status()

    def window_event(self, urgent):
        """Gọi từ luồng nghe sự kiện của Windows."""
        if self.clients:
            self.loop.call_soon_threadsafe(self._wake_status, urgent)

    def _wake_status(self, urgent):
        # Đổi cửa sổ thì đo ngay; mở/đóng thì chờ thêm chút cho gọn một lần.
        # Hai lần đo cách nhau ít nhất 0,2 giây để không ngốn CPU của game.
        due = self.loop.time() + (0.03 if urgent else 0.3)
        due = max(due, self.loop.time()
                  + 0.2 - (time.monotonic() - self._status_at))
        if self._status_timer is not None:
            if (not self._status_timer.cancelled()
                    and self.loop.time() < self._status_timer.when() <= due):
                return
            self._status_timer.cancel()
        self._status_timer = self.loop.call_at(due, self._status_wake.set)

    async def perf_loop(self):
        """Mỗi giây đo một lần, chỉ gửi cho điện thoại đang xem tab Hiệu năng."""
        while True:
            await asyncio.sleep(1.0)
            watchers = [ws for ws in self._perf_watchers if ws in self.clients]
            self._perf_watchers = set(watchers)
            if not watchers:
                continue
            try:
                if self._perf is None:
                    self._perf = await self.run_blocking(perf.PerfMonitor)
                pid = await self.run_blocking(win_control.foreground_pid)
                sample = await self.run_blocking(self._perf.sample, pid)
            except Exception as exc:
                log("Lỗi đo hiệu năng:", exc)
                continue
            msg = json.dumps(sample)
            for ws in watchers:
                try:
                    await ws.send(msg)
                except Exception:
                    self._perf_watchers.discard(ws)

    def _com_pool(self):
        """Một luồng riêng khởi tạo COM kiểu MTA cho âm thanh, bảng nhạc của
        Windows (dùng chung cho bài đang phát và ô hệ thống)."""
        if self._np_pool is None:
            import concurrent.futures
            self._np_pool = concurrent.futures.ThreadPoolExecutor(
                1, initializer=now_playing.init_thread,
                thread_name_prefix="hedeck-com")
        return self._np_pool

    def _sys_soon(self):
        if self._sys_kick is not None:
            self.loop.call_later(0.3, self._sys_kick.set)

    async def system_loop(self):
        """Mỗi giây đọc trạng thái mic / loa / sáng-tối cho điện thoại có ô
        hệ thống; độ sáng đọc chậm nên 30 giây một lần (hoặc ngay sau khi
        chỉnh). Chỉ gửi khi có gì đổi."""
        import time as _time
        self._sys_kick = asyncio.Event()
        while True:
            try:
                await asyncio.wait_for(self._sys_kick.wait(), timeout=1.0)
            except asyncio.TimeoutError:
                pass
            self._sys_kick.clear()
            for ws in list(self._sys_watchers):
                if ws not in self.clients:
                    self._sys_watchers.pop(ws, None)
            if not self._sys_watchers:
                continue
            want_bright = _time.monotonic() - self._sys_bright_at > 30
            try:
                st = await self.loop.run_in_executor(
                    self._com_pool(), system_ctl.state, want_bright)
            except Exception as exc:
                log("Không đọc được trạng thái hệ thống:", exc)
                continue
            if want_bright:
                self._sys_bright = st.get("brightness")
                self._sys_bright_at = _time.monotonic()
            st["brightness"] = self._sys_bright
            msg = json.dumps({"t": "system", **st})
            for ws in list(self._sys_watchers):
                if self._sys_watchers.get(ws) == msg:
                    continue
                try:
                    await ws.send(msg)
                    self._sys_watchers[ws] = msg
                except Exception:
                    self._sys_watchers.pop(ws, None)

    def _obs_changed(self):
        if self._obs_watchers:
            self._spawn(self._push_obs())

    async def _push_obs(self):
        msg = json.dumps({"t": "obs", **self.obs.public_state()})
        for ws in list(self._obs_watchers):
            if ws not in self.clients:
                self._obs_watchers.discard(ws)
                continue
            try:
                await ws.send(msg)
            except Exception:
                self._obs_watchers.discard(ws)
        if not self._obs_watchers:
            self.obs.want(False)

    async def now_playing_loop(self):
        """Mỗi giây đọc bài đang phát cho các điện thoại đang xem màn hình
        chờ; chỉ gửi khi có gì đổi. Bấm nút nhạc thì đọc lại ngay."""
        self._np_kick = asyncio.Event()
        while True:
            try:
                await asyncio.wait_for(self._np_kick.wait(), timeout=1.0)
            except asyncio.TimeoutError:
                pass
            self._np_kick.clear()
            watchers = [ws for ws in self._np_watchers if ws in self.clients]
            for ws in list(self._np_watchers):
                if ws not in self.clients:
                    self._np_watchers.pop(ws, None)
            if not watchers:
                continue
            try:
                info = await self.loop.run_in_executor(
                    self._com_pool(), now_playing.read)
            except Exception as exc:
                log("Không đọc được bài đang phát:", exc)
                continue
            msg = json.dumps({"t": "now_playing", "ok": info is not None,
                              **(info or {})})
            for ws in watchers:
                if self._np_watchers.get(ws) == msg:
                    continue
                try:
                    await ws.send(msg)
                    self._np_watchers[ws] = msg
                except Exception:
                    self._np_watchers.pop(ws, None)

    def now_playing_soon(self):
        if self._np_kick is not None:
            self.loop.call_later(0.35, self._np_kick.set)

    async def status_soon(self, delay=0.6):
        """Đóng hay chọn cửa sổ xong thì báo lại ngay, khỏi chờ nhịp 1,5 giây
        — số trên ô phải khớp với cửa sổ thật càng sớm càng tốt."""
        await asyncio.sleep(delay)
        await self.send_status(force=True)

    def _owns_window(self, app, hwnd):
        procs, dirs = catalog.match_of(app)
        return hwnd in win_control.windows_of(procs, dirs)

    def _describe_running(self):
        """Chạy ở luồng nền: liệt kê chương trình đang mở kèm tên và icon."""
        out, tokens = [], {}
        for prog in win_control.running_programs():
            path = prog["path"]
            token = hashlib.sha1(path.encode()).hexdigest()[:12]
            existing = next(
                (a["id"] for a in self.apps
                 if win_control.count_windows(
                     [(0, prog["exe"], path)], *catalog.match_of(a))), None)
            if path not in self._icon_cache:
                try:
                    self._icon_cache[path] = win_control.extract_icon_png(path)
                except Exception:
                    self._icon_cache[path] = None
            icon = self._icon_cache[path]
            name = win_control.describe_exe(path)
            tokens[token] = (path, name, icon)
            out.append({
                "token": token, "name": name, "exe": prog["exe"],
                "windows": prog["windows"], "title": prog["title"][:120],
                "app_id": existing,
                "icon": icon[0] if icon else None,
                "icon_native": icon[1] if icon else 0,
            })
        out.sort(key=lambda r: (r["app_id"] is not None, r["name"].lower()))
        return out, tokens

    async def adopt(self, token):
        found = self._running.get(token)
        if not found:
            return {"t": "error",
                    "msg": "Danh sách đã cũ, mở lại danh sách cửa sổ"}
        path, name, icon = found
        app = catalog.add_custom(name, path)
        if app["id"] not in self.by_id:
            if icon:
                app["icon"], app["icon_native"] = icon
            self._set_apps(sorted(self.apps + [app],
                                  key=lambda a: a["name"].lower()))
            await self.run_scan(catalog.save, self.apps)
            await self.broadcast_catalog()
            log(f"Đã thêm từ cửa sổ đang mở: {name} ({path})")
        return {"t": "adopted", "app_id": app["id"]}

    async def run_scene(self, steps):
        """Ô chế độ: mở/đóng lần lượt từng app. Chạy nền vì đóng app có thể
        mất vài giây mỗi cái, không được chặn các lệnh khác."""
        names = []
        for app, close in steps:
            procs, dirs = catalog.match_of(app)
            try:
                if close:
                    await self.run_blocking(win_control.close_app, procs,
                                            dirs=dirs)
                # Xét theo cửa sổ chứ không theo tiến trình: app chỉ còn chạy
                # ngầm ở khay hệ thống (Discord, Zalo...) hay explorer.exe
                # vốn luôn chạy vẫn phải được mở cửa sổ ra.
                elif not await self.run_blocking(win_control.windows_of,
                                                 procs, dirs):
                    await self.run_blocking(
                        win_control.launch, app["path"],
                        app.get("args", ""), app.get("workdir", ""))
                    await asyncio.sleep(0.4)
            except Exception as exc:
                log(f"chế độ: lỗi ở {app['name']}: {exc}")
            names.append(("đóng " if close else "mở ") + app["name"])
        log("chế độ:", ", ".join(names))
        await self.status_soon(1.0)

    # -- xử lý lệnh -------------------------------------------------------

    async def handle_command(self, ws, msg):
        kind = msg.get("t")

        if kind == "ping":
            return {"t": "pong", "ts": msg.get("ts")}

        if kind == "screen":
            if not ALLOW_SCREEN_VIEW:
                return {"t": "error", "msg": "Máy tính đã tắt chế độ xem màn hình"}
            if msg.get("off"):
                self._cursor_ws.pop(ws, None)
                if self._screen_last.pop(ws, None) is not None:
                    log("Đã ngừng xem màn hình.")
                return None
            try:
                source = sources.parse(msg.get("source"))
            except ValueError as exc:
                return {"t": "error", "msg": str(exc)}
            if msg.get("cursor"):
                fresh = ws not in self._cursor_ws
                self._cursor_ws[ws] = source
                if fresh:
                    self._spawn(self.cursor_loop(ws))
            self._spawn(self.send_screen(
                ws, str(msg.get("level", "mid")), msg.get("zoom", 1.0),
                source, bool(msg.get("tiles")), bool(msg.get("full"))))
            return None

        if kind == "sources":
            # Chế độ màn hình phụ: các màn hình và cửa sổ chọn được.
            if not ALLOW_SCREEN_VIEW:
                return {"t": "error", "msg": "Máy tính đã tắt chế độ xem màn hình"}
            try:
                mons, wins, vdd = await self.run_blocking(self.list_sources)
            except Exception as exc:
                return {"t": "error", "msg": f"Không đọc được danh sách màn hình: {exc}"}
            return {"t": "sources", "monitors": mons, "windows": wins,
                    "vdd": vdd}

        if kind == "pointer":
            return self.pointer(msg)

        if kind == "vdd":
            # Màn hình mở rộng thật: cắm thêm một màn hình vào Windows cho
            # điện thoại, rút ra khi điện thoại thôi dùng.
            if not ALLOW_SCREEN_VIEW:
                return {"t": "error", "msg": "Máy tính đã tắt chế độ xem màn hình"}
            if msg.get("on"):
                async with self._vdd_lock:     # bấm hai lần: chỉ cắm một màn
                    return await self.vdd_on(ws, msg.get("w", 0),
                                             msg.get("h", 0))
            self.vdd_release(delay=3)
            return None

        if kind == "vdd_install":
            if not ALLOW_SCREEN_VIEW:
                return {"t": "error", "msg": "Máy tính đã tắt chế độ xem màn hình"}
            try:
                parsec_vdd.install()
            except Exception as exc:
                return {"t": "vdd", "state": "error", "msg": str(exc)}
            log("Đang cài driver màn hình mở rộng — bấm Có (Yes) khi Windows hỏi.")
            return {"t": "vdd", "state": "installing"}

        if kind == "backup":
            # Bản sao bố cục (trang, ô, thiết lập) của điện thoại. iPhone dùng
            # bản web có thể mất dữ liệu trang; giữ ở đây để lấy lại được.
            device = self._ws_device.get(ws)
            data = msg.get("data")
            dev = self.state["devices"].get(device)
            if dev is None or not isinstance(data, dict):
                return None
            if len(json.dumps(data)) > 512 * 1024:
                return {"t": "error", "msg": "Bản sao lưu quá lớn"}
            if dev.get("backup") != data:
                dev["backup"] = data
                dev["backup_at"] = int(time.time())
                save_state(self.state)
            return None

        if kind == "relay":
            # Điện thoại deck để ở nhà nhận làm trạm bật máy (hoặc thôi làm).
            device = self._ws_device.get(ws)
            current = self.state.get("wake_relay") or {}
            if msg.get("on") and msg.get("ip"):
                relay = {
                    "ip": str(msg["ip"]), "port": int(msg.get("port", 8788)),
                    "device": device,
                    "name": self.state["devices"].get(device, {}).get(
                        "name", "Điện thoại"),
                }
                if relay != current:
                    self.state["wake_relay"] = relay
                    save_state(self.state)
                    log(f"Trạm bật máy: {relay['name']} ({relay['ip']})")
                    self._spawn(self.push_session())
            elif current.get("device") == device and current:
                self.state.pop("wake_relay", None)
                save_state(self.state)
                log("Đã tắt trạm bật máy.")
                self._spawn(self.push_session())
            return None

        if kind == "watch_volume":
            ids = msg.get("app_ids")
            self._volume_watch = set(ids) if isinstance(ids, list) else set()
            return None

        if kind == "catalog":
            if msg.get("keys"):
                self._keyed_ws.add(ws)
            if not self.catalog_ready:
                # Đang quét: báo để app hiện trạng thái chờ thay vì tưởng lỗi.
                return {"t": "catalog_pending"}
            return self.catalog_message(ws)

        if kind == "icons":
            keys = [k for k in (msg.get("keys") or [])[:2000]
                    if isinstance(k, str) and len(k) == 16 and k.isalnum()]
            self._spawn(self.send_icons(ws, keys))
            return None

        if kind == "blob_put":
            # Ảnh người dùng tự chọn cho ô / hình nền: giữ một bản ở đây.
            try:
                data = base64.b64decode(str(msg.get("data", "")))
                await self.run_blocking(self.blobs.put, str(msg.get("key")),
                                        data)
            except (ValueError, OSError) as exc:
                log("Không lưu được ảnh của điện thoại:", exc)
            return None

        if kind == "blob_get":
            key = str(msg.get("key"))
            if not blobs.KEY.match(key):
                return None
            data = await self.run_blocking(self.blobs.get, key)
            await ws.send(b"HDB1" + key.encode() + (data or b""))
            return None

        if kind == "blob_have":
            # Điện thoại hỏi máy tính đang thiếu ảnh nào để gửi bù.
            keys = [str(k) for k in (msg.get("keys") or [])[:400]]
            return {"t": "blob_missing",
                    "keys": [k for k in keys
                             if blobs.KEY.match(k) and not self.blobs.has(k)]}

        if kind == "rescan":
            self._spawn(self.load_catalog(rescan=True))
            return {"t": "catalog_pending"}

        if kind == "launch":
            if not self.catalog_ready:
                return {"t": "error", "msg": "Đang quét danh mục, thử lại sau vài giây"}
            app = self.by_id.get(msg.get("app_id"))
            if not app:
                return {"t": "error", "msg": "Không tìm thấy ứng dụng"}
            procs, dirs = catalog.match_of(app)
            result = await self.run_blocking(
                win_control.open_or_focus, app["path"], procs,
                args=app.get("args", ""), workdir=app.get("workdir", ""),
                toggle=bool(msg.get("toggle", True)), dirs=dirs,
                wait=45 if catalog.is_launcher_app(app) else 12,
            )
            log(f"launch {app['name']} -> {result}")
            return {"t": "launched", "app_id": app["id"], "result": result}

        if kind == "close":
            if not self.catalog_ready:
                return {"t": "error", "msg": "Đang quét danh mục, thử lại sau vài giây"}
            app = self.by_id.get(msg.get("app_id"))
            if not app:
                return {"t": "error", "msg": "Không tìm thấy ứng dụng"}
            procs, dirs = catalog.match_of(app)
            result = await self.run_blocking(
                win_control.close_app, procs, dirs=dirs)
            log(f"close {app['name']} -> {result}")
            return {"t": "closed", "app_id": app["id"], "result": result}

        if kind == "app_volume":
            if not self.catalog_ready:
                return {"t": "error", "msg": "Đang quét danh mục, thử lại sau"}
            app = self.by_id.get(msg.get("app_id"))
            if not app:
                return {"t": "error", "msg": "Không tìm thấy ứng dụng"}
            action = msg.get("action", "")
            ok, why, level, muted = await self.run_blocking(
                app_volume.apply, app["exe"], action
            )
            if not ok:
                return {"t": "error", "msg": why}
            log(f"âm lượng {app['name']} -> "
                f"{'tắt tiếng' if muted else f'{level * 100:.0f}%'}")
            return {"t": "volume", "app_id": app["id"],
                    "volume": level, "muted": muted}

        if kind in ("focus_window", "close_window"):
            app = self.by_id.get(msg.get("app_id"))
            hwnd = msg.get("hwnd")
            if not app or not isinstance(hwnd, int):
                return {"t": "error", "msg": "Không tìm thấy cửa sổ"}
            # Chỉ cho đụng vào cửa sổ của đúng app đó. Điện thoại không thể
            # gửi một số hwnd bất kỳ để đóng cửa sổ của chương trình khác.
            if not await self.run_blocking(self._owns_window, app, hwnd):
                return {"t": "error", "msg": "Cửa sổ đã đóng hoặc không thuộc app này"}
            fn = (win_control.focus_or_minimize if kind == "focus_window"
                  else win_control.close_window)
            result = await self.run_blocking(fn, hwnd)
            self._spawn(self.status_soon())
            return {"t": "window", "app_id": app["id"], "hwnd": hwnd,
                    "result": result}

        if kind == "now_playing_watch":
            if msg.get("on"):
                self._np_watchers[ws] = None
                self.now_playing_soon()
            else:
                self._np_watchers.pop(ws, None)
            return None

        if kind == "perf_watch":
            if msg.get("on"):
                self._perf_watchers.add(ws)
            else:
                self._perf_watchers.discard(ws)
            return None

        if kind == "running":
            out, tokens = await self.run_blocking(self._describe_running)
            self._running = tokens
            return {"t": "running", "apps": out}

        if kind == "adopt":
            if not self.catalog_ready:
                return {"t": "error", "msg": "Đang quét danh mục, thử lại sau"}
            return await self.adopt(msg.get("token"))

        if kind == "scene":
            if not self.catalog_ready:
                return {"t": "error", "msg": "Đang quét danh mục, thử lại sau"}
            raw = msg.get("steps")
            steps = []
            for step in (raw if isinstance(raw, list) else [])[:20]:
                if not isinstance(step, dict):
                    continue
                app = self.by_id.get(step.get("app_id"))
                if app:
                    steps.append((app, bool(step.get("close", False))))
            if not steps:
                return {"t": "error", "msg": "Chế độ không có app nào hợp lệ"}
            self._spawn(self.run_scene(steps))
            return {"t": "ok", "scene": len(steps)}

        if kind == "media":
            action = msg.get("action", "")
            if action not in win_control.MEDIA_KEYS:
                return {"t": "error", "msg": f"Phím media lạ: {action}"}
            await self.run_blocking(win_control.press_media, action)
            # Màn hình chờ đang hiện bài hát: cập nhật ngay (phát/dừng, bài
            # kế, âm lượng) thay vì đợi nhịp một giây.
            self.now_playing_soon()
            return {"t": "ok", "action": action}

        if kind == "power":
            if not ALLOW_POWER:
                return {"t": "error", "msg": "Máy tính đang tắt lệnh nguồn (khoá, ngủ, tắt máy)"}
            action = msg.get("action", "")
            if action not in power.ACTIONS:
                return {"t": "error", "msg": f"Hành động nguồn lạ: {action}"}
            force = bool(msg.get("force", False))
            log(f"nguồn: {action}{' (buộc đóng app)' if force else ''}")
            # Trả lời trước, làm sau: tắt máy xong thì hết đường gửi tin.
            self._spawn(self.power_later(action, force))
            return {"t": "power", "action": action}

        if kind in ("mouse_move", "mouse_button", "mouse_scroll",
                    "type_text", "key"):
            return self.remote_input(kind, msg)

        if kind == "macro":
            if not ALLOW_MACROS:
                return {"t": "error", "msg": "Máy tính đang tắt macro"}
            keys = msg.get("keys")
            combos = keys if isinstance(keys, list) else [keys]
            combos = [c for c in combos if isinstance(c, str) and c.strip()]
            if not combos:
                return {"t": "error", "msg": "Macro rỗng"}
            try:
                # Macro nhiều bước: tổ hợp phím, "wait:500", "text:...".
                await self.run_blocking(actions.run_macro, combos)
            except ValueError as exc:
                return {"t": "error", "msg": str(exc)}
            log("macro", " > ".join(combos))
            return {"t": "ok", "keys": combos}

        if kind == "macro_record":
            if not ALLOW_MACROS:
                return {"t": "error", "msg": "Máy tính đang tắt macro"}
            log("Đang ghi macro — gõ trên bàn phím máy tính, bấm Esc để dừng.")
            try:
                steps = await self.run_blocking(
                    actions.record_macro, msg.get("seconds", 15))
            except Exception as exc:
                return {"t": "error", "msg": f"Không ghi được: {exc}"}
            return {"t": "macro_recorded", "steps": steps}

        if kind == "open_url":
            try:
                url = await self.run_blocking(actions.open_url, msg.get("url"))
            except ValueError as exc:
                return {"t": "error", "msg": str(exc)}
            log("mở web", url)
            return {"t": "ok"}

        if kind == "text":
            if not ALLOW_REMOTE_INPUT:
                return {"t": "error", "msg": "Máy tính đang tắt điều khiển chuột và bàn phím"}
            try:
                await self.run_blocking(actions.type_snippet, msg.get("text"),
                                        bool(msg.get("enter")))
            except ValueError as exc:
                return {"t": "error", "msg": str(exc)}
            return {"t": "ok"}

        if kind == "system":
            try:
                text = await self.loop.run_in_executor(
                    self._com_pool(), system_ctl.run, str(msg.get("action")),
                    msg.get("params") or {})
            except Exception as exc:
                return {"t": "error", "msg": str(exc)}
            if str(msg.get("action", "")).startswith("brightness"):
                self._sys_bright_at = 0.0       # đọc lại độ sáng ngay
            self._sys_soon()
            log("hệ thống:", text)
            return {"t": "toast", "msg": text}

        if kind == "system_watch":
            if msg.get("on"):
                self._sys_watchers[ws] = None
                self._sys_soon()
            else:
                self._sys_watchers.pop(ws, None)
            return None

        if kind == "obs_watch":
            if msg.get("on"):
                self._obs_watchers.add(ws)
            else:
                self._obs_watchers.discard(ws)
            self.obs.want(bool(self._obs_watchers))
            return {"t": "obs", **self.obs.public_state()}

        if kind == "obs_config":
            cfg = {"host": str(msg.get("host") or "127.0.0.1")[:100],
                   "port": int(msg.get("port") or obs.DEFAULT_PORT),
                   "password": str(msg.get("password") or "")[:200]}
            self.state["obs"] = cfg
            save_state(self.state)
            self.obs.configure(cfg["host"], cfg["port"], cfg["password"])
            self.obs.want(True)
            log("Đã lưu thiết lập OBS.")
            return {"t": "obs", **self.obs.public_state()}

        if kind == "obs":
            try:
                await self.obs.run(str(msg.get("action")), msg.get("params") or {})
            except obs.ObsError as exc:
                return {"t": "error", "msg": str(exc)}
            except asyncio.TimeoutError:
                return {"t": "error", "msg": "OBS không trả lời"}
            return None

        if kind == "plugins":
            return {"t": "plugins", **self.plugins.listing()}

        if kind == "plugin_run":
            try:
                text = await self.run_blocking(
                    self.plugins.run, str(msg.get("plugin")),
                    str(msg.get("action")), msg.get("args") or {})
            except Exception as exc:
                return {"t": "error", "msg": str(exc)}
            return {"t": "toast", "msg": text} if text else {"t": "ok"}

        if kind == "plugin_state":
            # Hỏi song song, và bỏ lượt nếu lượt trước còn chạy: plugin gọi
            # mạng (Home Assistant tắt) có thể mất vài giây mỗi ô.
            if ws in self._plugin_state_busy:
                return None
            items = [it for it in (msg.get("items") or [])[:30]
                     if isinstance(it, dict)]
            self._plugin_state_busy.add(ws)
            try:
                states = await asyncio.gather(*(
                    self.run_blocking(
                        self.plugins.state, str(it.get("plugin")),
                        str(it.get("action")), it.get("args") or {})
                    for it in items))
            finally:
                self._plugin_state_busy.discard(ws)
            out = [{"plugin": it.get("plugin"), "action": it.get("action"),
                    "state": st} for it, st in zip(items, states)]
            return {"t": "plugin_state", "items": out}

        if kind == "layout_save":
            try:
                name = await self.run_blocking(
                    actions.save_layout, msg.get("name"), msg.get("data"))
            except (ValueError, OSError) as exc:
                return {"t": "error", "msg": f"Không lưu được: {exc}"}
            log(f"Đã lưu bố cục vào Tài liệu\\HeDeck\\{name}")
            return {"t": "toast", "msg": f"Đã lưu {name} vào Tài liệu\\HeDeck"}

        if kind == "layout_list":
            return {"t": "layout_list",
                    "files": await self.run_blocking(actions.list_layouts)}

        if kind == "layout_load":
            try:
                data = await self.run_blocking(actions.load_layout,
                                               msg.get("file"))
            except (LookupError, ValueError, OSError) as exc:
                return {"t": "error", "msg": str(exc)}
            return {"t": "layout_file", "data": data}

        return {"t": "error", "msg": f"Lệnh không hỗ trợ: {kind}"}

    def remote_input(self, kind, msg):
        """Touchpad và bàn phím ảo. Gọi thẳng, không qua luồng khác, để các
        lệnh chạy đúng thứ tự gửi. Di chuột không trả lời gì — 60 lần mỗi
        giây mà lần nào cũng trả lời thì chỉ tốn mạng."""
        if not ALLOW_REMOTE_INPUT:
            return {"t": "error", "msg": "Máy tính đang tắt điều khiển chuột và bàn phím"}
        try:
            if kind == "mouse_move":
                remote_input.move(msg.get("dx", 0), msg.get("dy", 0))
            elif kind == "mouse_button":
                remote_input.button(msg.get("button", "left"),
                                    msg.get("action", "click"))
            elif kind == "mouse_scroll":
                remote_input.scroll(msg.get("dy", 0), msg.get("dx", 0))
            elif kind == "type_text":
                remote_input.type_text(msg.get("text", ""))
            elif kind == "key":
                win_control.press_hotkey(str(msg.get("combo", "")))
        except (ValueError, TypeError) as exc:
            return {"t": "error", "msg": str(exc)}
        return None

    @staticmethod
    def list_sources():
        screen._dpi_aware()
        return sources.monitors(), sources.windows(), parsec_vdd.installed()

    async def vdd_on(self, ws, w, h):
        """Cắm màn hình mở rộng (hoặc dùng lại cái đang cắm), đặt độ phân giải
        hợp với điện thoại, trả về số thứ tự màn hình để điện thoại xem."""
        try:
            w, h = int(w), int(h)
        except (TypeError, ValueError):
            w, h = 0, 0
        if self._vdd_unplug:
            self._vdd_unplug.cancel()
            self._vdd_unplug = None
        if not await self.run_blocking(parsec_vdd.installed):
            return {"t": "vdd", "state": "missing"}
        try:
            fresh = self._vdd_idx is None
            if fresh:
                self._vdd_idx = await self.run_blocking(self.vdd.add)
                log("Đã cắm màn hình mở rộng cho điện thoại.")
            self._vdd_ws = ws
            # Windows cần chốc lát để nhận màn hình mới và bật lên màn nền.
            device = None
            for _ in range(30):
                device = await self.run_blocking(
                    parsec_vdd.find_monitor, self._vdd_idx)
                if device:
                    break
                await asyncio.sleep(0.25)
            if not device:
                raise parsec_vdd.VddError(
                    "Windows chưa bật màn hình mới. Mở Settings → Display, "
                    "chọn màn hình mới → Extend these displays")
            size = await self.run_blocking(parsec_vdd.set_mode, device, w, h)
            if fresh:
                await asyncio.sleep(0.8)
            mons = await self.run_blocking(self._monitors)
            mon = next((m for m in mons if m["device"] == device), None)
            if mon is None:
                raise parsec_vdd.VddError("Không thấy màn hình mới trong Windows")
            return {"t": "vdd", "state": "on", "monitor": mon["id"],
                    "w": mon["w"], "h": mon["h"],
                    "mode": list(size) if size else None}
        except parsec_vdd.VddError as exc:
            if str(exc) == "missing":
                return {"t": "vdd", "state": "missing"}
            self.vdd_release(delay=0)
            return {"t": "vdd", "state": "error", "msg": str(exc)}
        except Exception as exc:
            self.vdd_release(delay=0)
            log("Không cắm được màn hình mở rộng:", exc)
            return {"t": "vdd", "state": "error",
                    "msg": f"Không cắm được màn hình mở rộng: {exc}"}

    @staticmethod
    def _monitors():
        screen._dpi_aware()
        return sources.monitors()

    def vdd_release(self, delay=3.0):
        """Rút màn hình mở rộng sau delay giây (huỷ nếu điện thoại xin lại)."""
        if self._vdd_idx is None:
            return
        if self._vdd_unplug:
            self._vdd_unplug.cancel()

        def unplug():
            self._vdd_unplug = None
            idx, self._vdd_idx, self._vdd_ws = self._vdd_idx, None, None
            if idx is None:
                return
            self._spawn(self.run_blocking(self.vdd.remove, idx))
            log("Đã rút màn hình mở rộng.")
        self._vdd_unplug = self.loop.call_later(max(0.0, delay), unplug)

    def pointer(self, msg):
        """Chạm trên màn hình phụ: (x, y) là vị trí theo tỉ lệ 0..1 trong
        nguồn đang xem. Đặt con trỏ đúng chỗ rồi nhấp, cuộn hoặc kéo."""
        if not ALLOW_REMOTE_INPUT:
            return {"t": "error", "msg": "Máy tính đang tắt điều khiển chuột và bàn phím"}
        action = msg.get("action", "click")
        try:
            source = sources.parse(msg.get("source"))
            screen._dpi_aware()
            if source is None:
                import win32api
                w = win32api.GetSystemMetrics(0)
                h = win32api.GetSystemMetrics(1)
                rect = (0, 0, w, h)
            else:
                rect = sources.rect_of(*source)
            x, y = sources.to_screen(rect, msg.get("x"), msg.get("y"))
            if action in ("click", "double", "right", "down") and source:
                sources.focus(*source)
            remote_input.move_to(x, y)
            if action == "move":
                pass
            elif action == "right":
                remote_input.button("right", "click")
            elif action == "scroll":
                remote_input.scroll(msg.get("dy", 0), msg.get("dx", 0))
            elif action in ("click", "double", "down", "up"):
                remote_input.button("left", action)
            else:
                return {"t": "error", "msg": f"Thao tác lạ: {action}"}
        except LookupError as exc:
            return {"t": "screen_lost", "msg": str(exc)}
        except (ValueError, TypeError) as exc:
            return {"t": "error", "msg": str(exc)}
        return None

    async def power_later(self, action, force):
        await asyncio.sleep(0.8)
        await self.run_blocking(power.apply, action, force)

    # -- vòng đời một kết nối ---------------------------------------------

    # -- trình sửa bố cục trên máy tính -------------------------------------

    def _editor_devices(self):
        out = []
        for dev_id, dev in self.state["devices"].items():
            out.append({"id": dev_id, "name": dev.get("name", "Điện thoại"),
                        "has_backup": bool(dev.get("backup")),
                        "backup_at": dev.get("backup_at", 0),
                        "online": dev_id in self._ws_device.values()})
        return out

    async def _reply_later(self, ws, msg):
        try:
            reply = await self.handle_command(ws, msg)
            if reply:
                await ws.send(json.dumps(reply))
        except websockets.ConnectionClosed:
            pass
        except Exception as exc:
            log("Lỗi khi chạy lệnh:", exc)

    async def editor_session(self, ws):
        """Trang /bo-cuc: xem và sửa bố cục từng điện thoại bằng chuột. Lưu
        là cập nhật bản sao trên máy tính; điện thoại đang kết nối nhận ngay,
        chưa kết nối thì nhận ở lần vào sau (pc_rev tăng)."""
        log("Đã mở trình sửa bố cục trên máy tính.")
        await ws.send(json.dumps({
            "t": "editor_ready", "host_name": self.host_name,
            "devices": self._editor_devices(),
            "apps": catalog.public_view(self.apps) if self.catalog_ready else [],
            "plugins": self.plugins.listing()["plugins"]}))
        async for raw in ws:
            try:
                msg = json.loads(raw)
            except ValueError:
                continue
            kind = msg.get("t")
            if kind == "editor_get":
                dev = self.state["devices"].get(str(msg.get("device")))
                await ws.send(json.dumps({
                    "t": "editor_layout", "device": msg.get("device"),
                    "data": (dev or {}).get("backup")}))
            elif kind == "editor_save":
                dev_id = str(msg.get("device"))
                dev = self.state["devices"].get(dev_id)
                data = msg.get("data")
                ok = (dev is not None and isinstance(data, dict)
                      and isinstance(data.get("pages"), list)
                      and 0 < len(data["pages"]) <= 50
                      and len(json.dumps(data)) <= 512 * 1024)
                if not ok:
                    await ws.send(json.dumps({
                        "t": "editor_error", "msg": "Bố cục không hợp lệ"}))
                    continue
                dev["backup"] = data
                dev["backup_at"] = int(time.time())
                dev["pc_rev"] = int(dev.get("pc_rev", 0)) + 1
                save_state(self.state)
                pushed = 0
                for w, d in list(self._ws_device.items()):
                    if d == dev_id:
                        try:
                            await w.send(json.dumps({
                                "t": "layout_push", "data": data,
                                "pc_rev": dev["pc_rev"]}))
                            pushed += 1
                        except Exception:
                            pass
                log(f"Đã sửa bố cục của {dev.get('name', 'điện thoại')} "
                    f"trên máy tính{' (đã gửi sang điện thoại)' if pushed else ''}.")
                await ws.send(json.dumps({
                    "t": "editor_saved", "device": dev_id,
                    "pushed": pushed, "pc_rev": dev["pc_rev"]}))
            elif kind == "editor_blob":
                key = str(msg.get("key"))
                data = await self.run_blocking(self.blobs.get, key)
                await ws.send(json.dumps({
                    "t": "editor_blob", "key": key,
                    "data": base64.b64encode(data).decode() if data else ""}))
            elif kind == "editor_devices":
                await ws.send(json.dumps({
                    "t": "editor_devices", "devices": self._editor_devices()}))

    async def serve(self, ws):
        peer = ws.remote_address[0] if ws.remote_address else "?"

        allowed, why = self.guard.check(peer)
        if not allowed:
            try:
                await ws.send(json.dumps({"t": "error", "msg": why, "fatal": True}))
            except Exception:
                pass
            await ws.close()
            return

        authed = False
        try:
            async for raw in ws:
                try:
                    msg = json.loads(raw)
                except json.JSONDecodeError:
                    await ws.send(json.dumps({"t": "error", "msg": "JSON không hợp lệ"}))
                    continue

                kind = msg.get("t")

                if not authed and kind == "editor_hello":
                    # Trình sửa bố cục trên chính máy tính này (trang
                    # /bo-cuc mở trong trình duyệt của máy). Máy khác thì không.
                    # Kiểm cả Origin: trang web lạ mở trong trình duyệt của
                    # chính máy này cũng gọi được 127.0.0.1, chỉ trang
                    # /bo-cuc của agent mới được sửa bố cục.
                    origin = ws.request.headers.get("Origin", "") if ws.request else ""
                    if not (web_ui.is_loopback(peer)
                            and web_ui.is_editor_origin(origin)):
                        await ws.send(json.dumps({
                            "t": "error", "msg": "Chỉ dùng trên máy tính này",
                            "fatal": True}))
                        await ws.close()
                        return
                    await self.editor_session(ws)
                    return

                if not authed and kind == "pair":
                    if self.code_expired:
                        log("Có máy xin ghép cặp nhưng mã đã hết hạn "
                            "— bấm Mã mới (hoặc Enter) để lấy mã mới.")
                        await ws.send(json.dumps({
                            "t": "error",
                            "msg": "Mã đã hết hạn. Bấm \"Mã mới\" trên cửa sổ "
                                   "HeDeck ở máy tính để lấy mã mới.",
                        }))
                        continue

                    pubkey = msg.get("pubkey")
                    if not pubkey:
                        await ws.send(json.dumps({
                            "t": "error", "msg": "Thiếu khoá công khai"}))
                        continue

                    if str(msg.get("code", "")) != self.pair_code:
                        self.guard.record_failure(peer, "nhập sai mã ghép cặp")
                        await asyncio.sleep(1.0)   # làm chậm dò mã
                        await ws.send(json.dumps({
                            "t": "error", "msg": "Mã không đúng"}))
                        continue

                    device_id = msg.get("device_id") or secrets.token_hex(8)
                    # Ghép cặp lại (iPhone mất dữ liệu, cài lại app) ra mã
                    # thiết bị mới: mang theo bản sao bố cục gần nhất của máy
                    # cùng tên, để khỏi phải dựng lại từ đầu.
                    inherited = self.latest_backup(msg.get("device_name"))
                    self.state["devices"][device_id] = {
                        "pubkey": pubkey,
                        "name": msg.get("device_name", "Điện thoại"),
                        "ip": peer,
                        "paired_at": int(time.time()),
                    }
                    if inherited:
                        self.state["devices"][device_id]["backup"] = inherited
                    save_state(self.state)
                    self.guard.record_success(peer)
                    authed = True
                    self.clients.add(ws)
                    self._ws_device[ws] = device_id
                    log(f"Đã ghép cặp: {msg.get('device_name')} ({peer}) "
                        f"vân tay {security.fingerprint(pubkey)}")
                    await ws.send(json.dumps({
                        "t": "paired", "device_id": device_id,
                        "host_name": self.host_name,
                        "fingerprint": security.fingerprint(pubkey),
                        "wol": power.public_view(self.wol),
                        "v": AGENT_VERSION,
                        **self.session_info(),
                        "backup": inherited,
                    }))
                    self.new_pair_code()
                    continue

                if not authed and kind == "auth":
                    ok, why, code = self.verify(
                        peer, msg.get("device_id"), msg.get("ts"),
                        msg.get("nonce"), msg.get("sig"), msg.get("pubkey"),
                    )
                    if not ok:
                        if code == "unknown_device":
                            log("Điện thoại nhớ ghép cặp cũ nhưng agent đã "
                                "xoá danh sách điện thoại. Trên app: bánh răng "
                                "→ Quên thiết bị này, rồi ghép cặp lại.")
                        # Khoá đổi hoặc thiết bị lạ đều là tình huống bình
                        # thường sau khi cài lại app hay xoá danh sách, không
                        # phải dấu hiệu tấn công — đừng tính vào bộ đếm chặn.
                        if code not in ("key_changed", "clock_skew",
                                        "unknown_device"):
                            self.guard.record_failure(
                                peer, f"xác thực hỏng ({why})")
                        await ws.send(json.dumps({
                            "t": "error", "msg": why,
                            "code": code, "fatal": True}))
                        await ws.close()
                        return
                    self.guard.record_success(peer)
                    authed = True
                    self.clients.add(ws)
                    self._ws_device[ws] = msg["device_id"]
                    name = self.state["devices"][msg["device_id"]].get("name")
                    log(f"Đã kết nối: {name} ({peer})")
                    await ws.send(json.dumps({
                        "t": "auth_ok", "host_name": self.host_name,
                        "wol": power.public_view(self.wol),
                        "v": AGENT_VERSION,
                        **self.session_info(),
                        "backup": self.state["devices"][msg["device_id"]].get(
                            "backup"),
                        # Bố cục sửa trên máy tính (trình sửa bố cục): số
                        # lần sửa, điện thoại thấy lớn hơn lần đã nhận thì lấy.
                        "pc_rev": self.state["devices"][msg["device_id"]].get(
                            "pc_rev", 0)}))
                    continue

                if not authed:
                    self.guard.record_failure(peer, "gửi lệnh khi chưa xác thực")
                    await ws.send(json.dumps({"t": "error", "msg": "Chưa xác thực",
                                              "fatal": True}))
                    await ws.close()
                    return

                if kind in SLOW_COMMANDS:
                    # Macro có bước chờ, ghi macro: chạy nền, không chặn các
                    # lệnh khác (ping, bấm ô) của điện thoại trong lúc đó.
                    self._spawn(self._reply_later(ws, msg))
                    continue
                reply = await self.handle_command(ws, msg)
                if reply:
                    await ws.send(json.dumps(reply))
        except websockets.ConnectionClosed:
            pass
        except Exception as exc:
            log("Lỗi kết nối:", exc)
        finally:
            self.clients.discard(ws)
            self._status_sent.pop(ws, None)
            self._keyed_ws.discard(ws)
            self._ws_device.pop(ws, None)
            self._screen_last.pop(ws, None)
            self._cursor_ws.pop(ws, None)
            self._sys_watchers.pop(ws, None)
            if ws in self._obs_watchers:
                self._obs_watchers.discard(ws)
                self.obs.want(bool(self._obs_watchers))
            # Điện thoại mất kết nối (tắt màn hình, mất Wi-Fi): đợi một lúc
            # cho nó kết nối lại rồi mới rút màn hình mở rộng.
            if ws is self._vdd_ws:
                self.vdd_release(delay=20)


def parse_args():
    ap = argparse.ArgumentParser()
    ap.add_argument("--rescan", action="store_true", help="Quét lại Start Menu")
    ap.add_argument("--port", type=int, default=PORT)
    ap.add_argument("--console", action="store_true",
                    help="Chạy trong cửa sổ lệnh như bản cũ, không dùng khay")
    ap.add_argument("--tray", action="store_true",
                    help="Mở thẳng xuống khay hệ thống (dùng khi tự chạy)")
    ap.add_argument("--after-update", action="store_true",
                    help=argparse.SUPPRESS)
    return ap.parse_args()


async def main(args, on_ready=None):
    """Chạy agent. on_ready(agent, ip, port) báo cho cửa sổ khi đã sẵn sàng."""
    updater.cleanup()
    agent = Agent(rescan=args.rescan)
    agent.gui = on_ready is not None
    agent.loop = asyncio.get_running_loop()
    ip = lan_ip()

    zc = None
    try:
        from zeroconf import ServiceInfo
        from zeroconf.asyncio import AsyncZeroconf
        zc = AsyncZeroconf()
        info = ServiceInfo(
            SERVICE_TYPE,
            f"{agent.host_name}.{SERVICE_TYPE}",
            addresses=[socket.inet_aton(ip)],
            port=args.port,
            properties={"host": agent.host_name, "v": "1"},
        )
        await zc.async_register_service(info)
    except Exception as exc:
        log("Không bật được mDNS (vẫn dùng được bằng cách nhập IP):", exc)

    # Một lượt PowerShell mất 1–3 giây, chấp nhận được lúc khởi động. Hỏng thì
    # wol_info tự trả về danh sách rỗng kèm cảnh báo, không chặn agent.
    agent.wol = await agent.run_blocking(power.wol_info, ip)

    agent.print_banner(ip, args.port)
    if on_ready:
        on_ready(agent, ip, args.port)

    agent._spawn(agent.status_loop())
    agent._spawn(agent.perf_loop())
    agent._spawn(agent.now_playing_loop())
    agent._spawn(agent.system_loop())
    agent._spawn(agent.watch_console(ip, args.port))
    agent._spawn(agent.update_loop())
    # Dựng danh mục ở nền. Cổng đã mở trước nên điện thoại kết nối được ngay,
    # không phải chờ quét xong.
    agent._spawn(agent.load_catalog())

    # websockets bản cũ (môi trường ảo cài từ lâu) gọi móc này theo kiểu khác
    # và sẽ hỏng lúc bắt tay. Khi đó bỏ bản web, WebSocket vẫn chạy.
    extra = {"process_request": agent.web.process_request}
    if int(websockets.__version__.split(".")[0]) < 14:
        extra = {}
        log("Thư viện websockets quá cũ nên chưa phục vụ bản web. "
            "Chạy SUA_LOI_AGENT.bat để cài lại thư viện.")

    # Ngay sau khi tự cập nhật, bản cũ có thể chưa nhả cổng kịp: thử lại vài
    # giây thay vì chết với lỗi "cổng đã có người dùng".
    for attempt in range(10):
        try:
            server = await websockets.serve(
                agent.serve, "0.0.0.0", args.port,
                ping_interval=20, ping_timeout=20, max_size=32 * 2 ** 20,
                # Chỉ nén tin chữ; ảnh đã nén sẵn thì gửi thẳng.
                compression=None, extensions=ws_frames.extensions(),
                # Cùng cổng: yêu cầu thường là tải bản web, WebSocket đi tiếp.
                **extra)
            break
        except OSError:
            if attempt == 9:
                log(f"Cổng {args.port} đang bị chiếm. Có thể một agent bản cũ "
                    "(cửa sổ lệnh màu đen) vẫn đang chạy — tắt nó rồi mở lại.")
                raise
            await asyncio.sleep(1)
    try:
        await asyncio.Future()
    finally:
        server.close()


def start_in_thread(args):
    """Chạy agent ở luồng nền, để luồng chính lo cửa sổ và icon ở khay."""
    def starter(on_ready):
        def target():
            try:
                asyncio.run(main(args, on_ready))
            except Exception:
                import traceback
                traceback.print_exc()
        thread = threading.Thread(target=target, daemon=True,
                                  name="hedeck-agent")
        thread.start()
        return thread
    return starter


if __name__ == "__main__":
    if sys.platform != "win32":
        print("Agent này chỉ chạy trên Windows.")
        sys.exit(1)
    args = parse_args()

    # Đã có agent chạy (thường là đang ẩn ở khay): nhờ nó hiện cửa sổ lên
    # rồi thoát, thay vì chạy agent thứ hai tranh cổng.
    if not instance.acquire(wait_seconds=20 if args.after_update else 0):
        instance.ask_running_to_show()
        print("HeDeck Agent đang chạy rồi — xem icon ở khay hệ thống.")
        sys.exit(0)

    tray_ui = None
    if not args.console:
        try:
            import tray_ui
        except Exception as exc:
            if updater.FROZEN:
                # Bản .exe không có cửa sổ lệnh để lùi về: báo lỗi rồi thoát,
                # đừng chạy ngầm mà không ai thấy.
                import ctypes
                ctypes.windll.user32.MessageBoxW(
                    None, f"Không mở được cửa sổ agent: {exc}",
                    "HeDeck Agent", 0x10)
                sys.exit(1)
            print("Không mở được cửa sổ agent, chạy trong cửa sổ lệnh:", exc)

    if tray_ui:
        tray_ui.run(start_in_thread(args), start_hidden=args.tray)
    else:
        try:
            asyncio.run(main(args))
        except KeyboardInterrupt:
            print("\nĐã dừng agent.")
