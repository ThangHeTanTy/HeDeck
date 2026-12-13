"""Điều khiển OBS Studio qua obs-websocket v5 (có sẵn trong OBS 28 trở lên:
Tools → WebSocket Server Settings).

Agent tự kết nối tới OBS trên chính máy này (mặc định ws://127.0.0.1:4455),
giữ trạng thái (cảnh đang phát, đang LIVE / đang ghi kèm thời gian, nguồn bật
/ tắt, âm thanh tắt tiếng) và đẩy cho điện thoại mỗi khi đổi. Ô OBS trên
điện thoại: đổi cảnh, bật/tắt nguồn, tắt tiếng mic/nhạc, bắt đầu/dừng phát và
ghi — ô đỏ chữ LIVE khi đang phát.

Giao thức: https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md
"""

import asyncio
import base64
import hashlib
import itertools
import json

# Nhóm sự kiện cần nghe (EventSubscription): General 1, Config 2, Scenes 4,
# Inputs 8, Transitions 16, Filters 32, Outputs 64, SceneItems 128.
EVENTS = 1 | 4 | 8 | 64 | 128

DEFAULT_PORT = 4455


def auth_string(password, salt, challenge):
    """Chuỗi xác thực theo obs-websocket v5:
    base64(sha256(base64(sha256(mật khẩu + salt)) + challenge))."""
    secret = base64.b64encode(
        hashlib.sha256((password + salt).encode()).digest()).decode()
    return base64.b64encode(
        hashlib.sha256((secret + challenge).encode()).digest()).decode()


def timecode_seconds(tc):
    """'01:02:03.456' → 3723."""
    try:
        h, m, s = (tc or "").split(":")
        return int(h) * 3600 + int(m) * 60 + int(float(s))
    except (ValueError, AttributeError):
        return 0


class ObsError(Exception):
    pass


class ObsClient:
    """Một kết nối tới OBS, tự nối lại khi OBS mở lại."""

    def __init__(self, on_change=None, log=print):
        self.host = "127.0.0.1"
        self.port = DEFAULT_PORT
        self.password = ""
        self.on_change = on_change or (lambda: None)
        self.log = log
        self._ws = None
        self._ids = itertools.count(1)
        self._pending = {}
        self._task = None
        self._wanted = False
        self.error = ""
        self.state = self._empty()

    @staticmethod
    def _empty():
        return {
            "connected": False,
            "scenes": [],
            "scene": "",
            "streaming": False,
            "stream_time": 0,
            "recording": False,
            "record_time": 0,
            "inputs": {},       # tên nguồn âm thanh -> đang tắt tiếng
            "items": {},        # "cảnh|nguồn" -> đang bật
        }

    # ------------------------------------------------------------ kết nối

    def configure(self, host=None, port=None, password=None):
        if host:
            self.host = str(host)[:100]
        if port:
            self.port = int(port)
        if password is not None:
            self.password = str(password)[:200]
        if self._ws is not None:
            asyncio.ensure_future(self._ws.close())

    def want(self, on):
        """Bật vòng kết nối khi có điện thoại cần ô OBS."""
        self._wanted = on
        if on and (self._task is None or self._task.done()):
            self._task = asyncio.ensure_future(self._run())

    async def _run(self):
        import websockets
        while self._wanted:
            url = f"ws://{self.host}:{self.port}"
            before = self.error
            try:
                async with websockets.connect(url, max_size=8 * 2 ** 20,
                                              open_timeout=4) as ws:
                    await self._handshake(ws)
                    self._ws = ws
                    self.error = ""
                    self.state["connected"] = True
                    reader = asyncio.ensure_future(self._reader(ws))
                    await self._refresh()
                    self.on_change()
                    ticker = asyncio.ensure_future(self._ticker())
                    try:
                        await reader
                    finally:
                        ticker.cancel()
                    self.error = "OBS đã đóng"
            except ObsError as exc:
                self.error = str(exc)
            except Exception:
                self.error = "OBS chưa mở, hoặc chưa bật WebSocket Server"
            self._ws = None
            for fut in self._pending.values():
                if not fut.done():
                    fut.set_exception(ObsError("Mất kết nối OBS"))
            self._pending.clear()
            if self.state["connected"]:
                self.state = self._empty()
                self.on_change()
            elif self.error != before:
                self.on_change()      # để ô OBS báo lý do (sai mật khẩu...)
            await asyncio.sleep(3)

    async def _handshake(self, ws):
        hello = json.loads(await asyncio.wait_for(ws.recv(), 5))
        if hello.get("op") != 0:
            raise ObsError("OBS trả lời lạ")
        identify = {"rpcVersion": 1, "eventSubscriptions": EVENTS}
        auth = hello.get("d", {}).get("authentication")
        if auth:
            if not self.password:
                raise ObsError("OBS cần mật khẩu WebSocket — nhập trong ô OBS")
            identify["authentication"] = auth_string(
                self.password, auth["salt"], auth["challenge"])
        await ws.send(json.dumps({"op": 1, "d": identify}))
        try:
            reply = json.loads(await asyncio.wait_for(ws.recv(), 5))
        except Exception:
            raise ObsError("Sai mật khẩu WebSocket của OBS")
        if reply.get("op") != 2:
            raise ObsError("Sai mật khẩu WebSocket của OBS")

    async def _reader(self, ws):
        async for raw in ws:
            try:
                msg = json.loads(raw)
            except ValueError:
                continue
            op, d = msg.get("op"), msg.get("d", {})
            if op == 7:
                fut = self._pending.pop(d.get("requestId"), None)
                if fut and not fut.done():
                    status = d.get("requestStatus", {})
                    if status.get("result"):
                        fut.set_result(d.get("responseData") or {})
                    else:
                        fut.set_exception(ObsError(
                            status.get("comment") or "OBS từ chối lệnh"))
            elif op == 5:
                self._event(d.get("eventType"), d.get("eventData") or {})

    async def request(self, kind, data=None):
        ws = self._ws
        if ws is None:
            raise ObsError(self.error or "Chưa kết nối OBS")
        rid = str(next(self._ids))
        fut = asyncio.get_running_loop().create_future()
        self._pending[rid] = fut
        await ws.send(json.dumps({"op": 6, "d": {
            "requestType": kind, "requestId": rid,
            "requestData": data or {}}}))
        return await asyncio.wait_for(fut, 5)

    # ------------------------------------------------------------ trạng thái

    async def _refresh(self):
        st = self.state
        scenes = await self.request("GetSceneList")
        st["scenes"] = [s.get("sceneName", "") for s in
                        reversed(scenes.get("scenes", []))]
        st["scene"] = scenes.get("currentProgramSceneName", "")
        await self._output_status()
        inputs = await self.request("GetInputList")
        muted = {}
        for inp in inputs.get("inputs", []):
            name = inp.get("inputName", "")
            try:
                r = await self.request("GetInputMute", {"inputName": name})
                muted[name] = bool(r.get("inputMuted"))
            except ObsError:
                pass        # nguồn không có âm thanh
        st["inputs"] = muted
        items = {}
        for scene in st["scenes"]:
            try:
                r = await self.request("GetSceneItemList", {"sceneName": scene})
            except ObsError:
                continue
            for it in r.get("sceneItems", []):
                items[f"{scene}|{it.get('sourceName', '')}"] = {
                    "id": it.get("sceneItemId"),
                    "on": bool(it.get("sceneItemEnabled"))}
        self._item_ids = {k: v["id"] for k, v in items.items()}
        st["items"] = {k: v["on"] for k, v in items.items()}

    async def _output_status(self):
        st = self.state
        try:
            s = await self.request("GetStreamStatus")
            st["streaming"] = bool(s.get("outputActive"))
            st["stream_time"] = timecode_seconds(s.get("outputTimecode"))
        except ObsError:
            pass
        try:
            r = await self.request("GetRecordStatus")
            st["recording"] = bool(r.get("outputActive"))
            st["record_time"] = timecode_seconds(r.get("outputTimecode"))
        except ObsError:
            pass

    async def _ticker(self):
        """Đang LIVE / đang ghi: cập nhật đồng hồ mỗi giây."""
        while True:
            await asyncio.sleep(1)
            if self.state["streaming"] or self.state["recording"]:
                try:
                    await self._output_status()
                    self.on_change()
                except Exception:
                    pass

    def _event(self, kind, data):
        st = self.state
        if kind == "CurrentProgramSceneChanged":
            st["scene"] = data.get("sceneName", "")
        elif kind == "StreamStateChanged":
            st["streaming"] = bool(data.get("outputActive"))
            if not st["streaming"]:
                st["stream_time"] = 0
        elif kind == "RecordStateChanged":
            st["recording"] = bool(data.get("outputActive"))
            if not st["recording"]:
                st["record_time"] = 0
        elif kind == "InputMuteStateChanged":
            st["inputs"][data.get("inputName", "")] = bool(data.get("inputMuted"))
        elif kind == "SceneItemEnableStateChanged":
            scene = data.get("sceneName", "")
            for key, iid in getattr(self, "_item_ids", {}).items():
                if key.startswith(scene + "|") and iid == data.get("sceneItemId"):
                    st["items"][key] = bool(data.get("sceneItemEnabled"))
        elif kind in ("SceneListChanged", "SceneItemCreated",
                      "SceneItemRemoved", "InputCreated", "InputRemoved",
                      "SceneNameChanged", "InputNameChanged"):
            asyncio.ensure_future(self._refresh_then_notify())
            return
        else:
            return
        self.on_change()

    async def _refresh_then_notify(self):
        try:
            await self._refresh()
        finally:
            self.on_change()

    # -------------------------------------------------------------- lệnh

    async def run(self, action, params):
        params = params or {}
        if action == "scene":
            await self.request("SetCurrentProgramScene",
                               {"sceneName": params.get("scene", "")})
        elif action == "stream":
            await self.request("ToggleStream")
        elif action == "record":
            await self.request("ToggleRecord")
        elif action == "mute":
            await self.request("ToggleInputMute",
                               {"inputName": params.get("input", "")})
        elif action == "source":
            key = f"{params.get('scene', '')}|{params.get('source', '')}"
            iid = getattr(self, "_item_ids", {}).get(key)
            if iid is None:
                raise ObsError("Không thấy nguồn này trong cảnh")
            await self.request("SetSceneItemEnabled", {
                "sceneName": params.get("scene", ""), "sceneItemId": iid,
                "sceneItemEnabled": not self.state["items"].get(key, False)})
        else:
            raise ObsError(f"Lệnh OBS lạ: {action}")

    def public_state(self):
        st = dict(self.state)
        st["error"] = self.error
        st["host"], st["port"] = self.host, self.port
        st["has_password"] = bool(self.password)
        return st
