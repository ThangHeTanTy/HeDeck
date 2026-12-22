"""Kiểm tra agent trước khi chạy thật.

Bắt những lỗi mà mắt người dễ bỏ sót: một lời gọi bị mất sau khi sửa code, một
lệnh khai báo nhưng chưa nối vào đâu, một nhánh không bao giờ chạy tới.

    python kiem_tra_agent.py

Chạy được trên mọi hệ điều hành — chỉ đọc và phân tích mã nguồn, không cần
Windows và không mở cổng mạng.
"""

import ast
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).parent
FAILED = []


def check(name, condition, detail=""):
    mark = "OK  " if condition else "HỎNG"
    print(f"  [{mark}] {name}")
    if not condition:
        if detail:
            print(f"         {detail}")
        FAILED.append(name)


def parse(filename):
    return ast.parse((HERE / filename).read_text(encoding="utf-8"))


def called_names(tree):
    """Mọi tên hàm được gọi trực tiếp: foo() hoặc obj.foo()."""
    names = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Call):
            f = node.func
            if isinstance(f, ast.Attribute):
                names.add(f.attr)
            elif isinstance(f, ast.Name):
                names.add(f.id)
    return names


def referenced_names(tree):
    """Mọi tên được nhắc tới, kể cả khi chỉ truyền đi chứ không gọi.

    Cần thiết vì nhiều thứ hợp lệ không xuất hiện dưới dạng lời gọi:
    thuộc tính `self.code_expired`, hàm truyền cho executor
    `run_blocking(self.snapshot)`, hay callback `add_done_callback(self._x)`.
    """
    names = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Attribute):
            names.add(node.attr)
        elif isinstance(node, ast.Name):
            names.add(node.id)
    return names


def function_body(tree, name):
    for node in ast.walk(tree):
        if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
            if node.name == name:
                return node
    return None


def main():
    print("=" * 62)
    print("Kiểm tra agent HeDeck")
    print("=" * 62)

    agent = parse("agent.py")
    catalog = parse("catalog.py")

    # --- Mọi vòng lặp nền phải thật sự được khởi động trong main() ---------
    print("\n[Tác vụ nền được khởi động trong main]")
    main_fn = function_body(agent, "main")
    started = called_names(main_fn) if main_fn else set()

    for task in ("status_loop", "watch_console", "load_catalog", "perf_loop",
                 "update_loop"):
        check(
            f"main() có gọi {task}()",
            task in started,
            f"Thiếu lời gọi {task} — tác vụ này sẽ không bao giờ chạy.",
        )

    # --- Mọi phương thức định nghĩa phải được dùng ở đâu đó ----------------
    print("\n[Không có phương thức nào bị bỏ quên]")
    used = referenced_names(agent)
    agent_cls = next(
        (n for n in ast.walk(agent)
         if isinstance(n, ast.ClassDef) and n.name == "Agent"), None
    )
    orphans = []
    if agent_cls:
        for node in agent_cls.body:
            if isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                if node.name.startswith("__"):
                    continue
                if node.name not in used:
                    orphans.append(node.name)
    check(
        "mọi phương thức của Agent đều được gọi",
        not orphans,
        f"Không ai gọi: {', '.join(orphans)}" if orphans else "",
    )

    # --- Mọi lệnh app gửi lên đều phải có nhánh xử lý ----------------------
    print("\n[Lệnh mà agent hiểu]")
    source = (HERE / "agent.py").read_text(encoding="utf-8")
    for cmd in ("ping", "catalog", "rescan", "launch", "close",
                "media", "macro", "app_volume", "watch_volume", "power",
                "running", "adopt", "scene", "perf_watch"):
        check(f'có xử lý lệnh "{cmd}"', f'kind == "{cmd}"' in source)
    check("có xử lý touchpad và bàn phím ảo",
          '"mouse_move", "mouse_button", "mouse_scroll"' in source
          and '"type_text", "key"' in source)
    check("touchpad gọi thẳng, không qua luồng khác (giữ đúng thứ tự)",
          "return self.remote_input(kind, msg)" in source)
    perf_src = (HERE / "perf.py").read_text(encoding="utf-8")
    check("đọc RTSS chỉ mở vùng nhớ có sẵn, không tạo mới",
          "OpenFileMappingW" in perf_src and "CreateFileMapping" not in perf_src
          and "tagname" not in perf_src,
          "Tạo vùng nhớ cùng tên khi RTSS chưa chạy sẽ làm hỏng RTSS.")
    check("offset mảng frametime của RTSS đúng như header (924)",
          "_FT_BUF = 924" in perf_src)
    check("trạng thái gửi kèm app đang ở trước (tự đổi trang)",
          '"fg": front' in source)
    check('có xử lý lệnh "focus_window" và "close_window"',
          'kind in ("focus_window", "close_window")' in source)
    check("chỉ đụng vào cửa sổ thuộc đúng app",
          "self._owns_window," in source,
          "Thiếu thì điện thoại gửi hwnd bất kỳ là đóng được cửa sổ khác.")

    # --- Danh mục ---------------------------------------------------------
    print("\n[Danh mục ứng dụng]")
    cat_src = (HERE / "catalog.py").read_text(encoding="utf-8")
    check("có hằng số phiên bản danh mục", "CATALOG_VERSION" in cat_src)
    check("quét và lấy icon là hai bước tách rời",
          "def attach_icons" in cat_src and "def scan_start_menu" in cat_src)
    check("quét mặc định không kèm icon",
          "def scan_start_menu(with_icons: bool = False)" in cat_src,
          "Quét kèm icon sẽ chậm và làm app chờ lâu.")
    check("có khởi tạo COM cho luồng nền", "CoInitialize" in cat_src)

    check("khử trùng lặp theo file đích + tham số, không chỉ theo .exe",
          "launchers.shortcut_key(target, args)" in cat_src,
          "Chỉ so .exe thì mọi game Riot bị gộp thành 'Riot Client'.")
    check("quét cả Desktop và game từ launcher",
          "desktops()" in cat_src and "launchers.all_games" in cat_src)
    check("giữ nguyên app_id cũ cho shortcut không tham số",
          "if args:" in cat_src.split("def _app_id", 1)[1][:400])

    # --- Trạng thái -------------------------------------------------------
    print("\n[Đo trạng thái]")
    win_src = (HERE / "win_control.py").read_text(encoding="utf-8")
    check("đếm cửa sổ trong một lượt duyệt",
          "def window_table" in win_src)
    check("không đếm desktop/taskbar là cửa sổ của File Explorer",
          '"progman"' in win_src and '"shell_traywnd"' in win_src)
    check("không bao giờ giết explorer.exe",
          '_NEVER_KILL = {"explorer.exe"}' in win_src)
    check("vòng đo trạng thái dùng window_table",
          "win_control.window_table()" in source,
          "Gọi windows_of cho từng app sẽ tốn gấp hàng chục lần.")

    # --- Nguồn và bật máy từ xa ------------------------------------------
    print("\n[Nguồn và Wake-on-LAN]")
    pw_src = (HERE / "power.py").read_text(encoding="utf-8")
    check("agent lấy thông tin Wake-on-LAN lúc khởi động",
          "power.wol_info" in source)
    check("điện thoại nhận MAC lúc ghép cặp và lúc kết nối lại",
          source.count('"wol": power.public_view(self.wol)') >= 2,
          "Thiếu thì điện thoại không biết MAC để bật máy.")
    check("báo phiên bản agent cho app lúc ghép cặp và kết nối",
          source.count('"v": AGENT_VERSION') >= 2,
          "Thiếu thì app không phát hiện được agent cũ chưa chạy lại.")
    check("lệnh nguồn trả lời trước rồi mới thực hiện",
          "self.power_later(" in source)
    check("tắt máy là tắt hẳn, không qua Fast Startup",
          "/hybrid" not in pw_src)

    # --- Cập nhật -------------------------------------------------------
    print("\n[Cập nhật từ GitHub]")
    up_src = (HERE / "updater.py").read_text(encoding="utf-8")
    console = ast.get_source_segment(source, function_body(agent, "watch_console")) or ""
    loop_src = ast.get_source_segment(source, function_body(agent, "update_loop")) or ""
    check("cửa sổ lệnh: chỉ cài khi người dùng gõ C",
          "self.self_update()" in console and "self_update" not in loop_src
          and source.count("self.self_update()") == 1,
          "Agent không được tự cài bản mới khi chưa hỏi người dùng.")
    check("kiểm tra SHA-256 file tải về", "sha.hexdigest()" in up_src)
    check("bản chạy từ mã nguồn không tự ghi đè file",
          "FROZEN and" in up_src.split("def can_self_update", 1)[1][:120])

    # --- Cửa sổ và khay hệ thống -----------------------------------------
    print("\n[Cửa sổ và khay hệ thống]")
    ui_src = (HERE / "tray_ui.py").read_text(encoding="utf-8")
    ui = parse("tray_ui.py")
    ask = ast.get_source_segment(ui_src, function_body(ui, "ask_update")) or ""
    check("bấm X chỉ ẩn cửa sổ, agent vẫn chạy",
          'protocol("WM_DELETE_WINDOW", self.hide)' in ui_src)
    check("chỉ thoát hẳn từ menu chuột phải ở khay",
          ui_src.count("self.quit()") == 1 and '"Thoát HeDeck Agent"' in ui_src)
    check("cửa sổ chỉ cập nhật sau khi người dùng đồng ý",
          "askyesno" in ask and "self_update()" in ask
          and ui_src.count("self_update()") == 1)
    check("gỡ icon ở khay trước khi tự mở lại bản mới",
          "updater.before_restart.append" in ui_src
          and "for hook in before_restart" in up_src)
    check("mở lần hai thì hiện cửa sổ cũ, không chạy agent thứ hai",
          "instance.acquire(" in source and "instance.ask_running_to_show()" in source)

    # --- Bản web ---------------------------------------------------------
    print("\n[Bản web cho iPhone, iPad, trình duyệt]")
    web_src = (HERE / "web_ui.py").read_text(encoding="utf-8")
    check("phục vụ bản web trên cùng cổng với WebSocket",
          '"process_request": agent.web.process_request' in source)
    check("yêu cầu WebSocket đi tiếp, không bị trả nhầm file",
          '"websocket" in request.headers.get("Upgrade"' in web_src)
    check("chỉ trả trang cho máy trong mạng nội bộ",
          "security.is_private_ip(peer)" in web_src)
    check("chặn đường dẫn ../ ra ngoài thư mục web",
          "file.relative_to(self.root)" in web_src)
    check("hỗ trợ tải từng đoạn (Safari cần để phát video giữ màn hình sáng)",
          '"Partial Content"' in web_src)

    # --- Từ xa: Tailscale, trạm bật máy, xem màn hình ---------------------
    print("\n[Dùng từ xa]")
    scr_src = (HERE / "screen.py").read_text(encoding="utf-8")
    sec_src = (HERE / "security.py").read_text(encoding="utf-8")
    check("nhận kết nối qua Tailscale nhưng vẫn chặn Internet trực tiếp",
          "100.64.0.0/10" in sec_src and "is_tailscale_ip(str(ip))" in sec_src)
    check("gửi địa chỉ Tailscale, trạm bật máy và khoá lệnh lúc kết nối",
          source.count("**self.session_info()") >= 2)
    check("chỉ xem màn hình khi đã xác thực, có công tắc tắt",
          "ALLOW_SCREEN_VIEW" in source
          and source.index('if kind == "screen"') > source.index("async def handle_command"))
    check("báo trong log khi có điện thoại đang xem màn hình",
          "đang xem màn hình máy này" in source)
    fw_src = (HERE / "firewall.py").read_text(encoding="utf-8")
    check("mở tường lửa chỉ cho mạng Tailscale, không cho Internet",
          "-RemoteAddress 100.64.0.0/10" in fw_src
          and "-RemoteAddress 100.64.0.0/10" in (HERE / "MO_TAILSCALE.bat").read_text(encoding="utf-8"))
    check("màn hình đứng yên thì không gửi lại ảnh",
          'if digest == state.get("digest")' in scr_src and "def _crop(" in scr_src)
    import screen
    T = screen.TILE
    check("chỉ gửi phần màn hình thay đổi: gộp ô liền nhau, cắt đúng mép ảnh",
          screen._merge_rows([(0, 0), (T, 0), (3 * T, 0), (0, T)], 3 * T + 50, T + 20)
          == [(0, 0, 2 * T, T), (3 * T, 0, 50, T), (0, T, T, 20)])
    check("gói con trỏ riêng 9 byte",
          len(screen.cursor_packet(-1, 300, 2)) == 9)

    # --- Tốc độ ------------------------------------------------------------
    print("\n[Tốc độ]")
    import win_events
    clock = [0.0]
    gate = win_events.Throttle(gap=0.05, clock=lambda: clock[0])
    burst = [gate.ok(True), gate.ok(True), gate.ok(False)]
    clock[0] = 0.06
    burst.append(gate.ok(True))
    check("sự kiện cửa sổ: bỏ thứ nằm trong cửa sổ, gom sự kiện dồn dập",
          win_events.wanted(3, 100, 0, 0)
          and not win_events.wanted(0x8002, 100, -4, 0)
          and not win_events.wanted(0x8002, 100, 0, 2)
          and not win_events.wanted(3, 0, 0, 0)
          and win_events.is_urgent(3) and not win_events.is_urgent(0x8001)
          and burst == [True, False, True, True])
    check("trạng thái không đổi thì không gửi lại, vừa bấm xong thì luôn gửi",
          "if not force and last == msg" in source
          and "await self.send_status(force=True)" in source)
    check("ảnh đã nén sẵn thì không nén thêm lần nữa",
          "extensions=ws_frames.extensions()" in source
          and "Opcode.BINARY" in (HERE / "ws_frames.py").read_text(encoding="utf-8"))
    import blobs
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        store = blobs.Blobs(pathlib.Path(tmp) / "anh")
        data = b"\x89PNG thu"
        key = blobs.key_of(data)
        store.put(key, data)
        bad = 0
        for k, d in ((key, b"khac"), ("../agent.json", data), ("", data),
                     (key, b"")):
            try:
                store.put(k, d)
            except ValueError:
                bad += 1
        check("kho ảnh riêng: đọc lại đúng, từ chối tên lạ và nội dung sai mã",
              store.get(key) == data and store.has(key) and bad == 4
              and store.get("../agent.json") is None)

    # --- Màn hình phụ ------------------------------------------------------
    print("\n[Màn hình phụ]")
    sys.path.insert(0, str(HERE))
    import sources
    check("đọc nguồn màn hình / cửa sổ điện thoại gửi",
          sources.parse({"monitor": 1}) == ("monitor", 1)
          and sources.parse({"window": "655"}) == ("window", 655)
          and sources.parse(None) is None)
    bad = 0
    for junk in ({"monitor": -1}, {"monitor": "x"}, {"window": 0}):
        try:
            sources.parse(junk)
        except ValueError:
            bad += 1
    check("từ chối nguồn không hợp lệ", bad == 3)
    # Màn hình thứ hai đặt bên trái màn hình chính: toạ độ x âm.
    check("đổi chạm trên điện thoại ra đúng pixel trên Windows",
          sources.to_screen((-1920, 0, 1920, 1080), 0.5, 0.5) == (-960, 540)
          and sources.to_screen((0, 0, 100, 100), 1.0, 1.0) == (99, 99)
          and sources.to_screen((0, 0, 100, 100), 7, -3) == (99, 0))
    check("con trỏ ngoài nguồn thì ẩn, trong nguồn thì tính theo nguồn",
          sources.relative_cursor((1920, 0, 1280, 720), 2000, 10, 1) == (80, 10, 1)
          and sources.relative_cursor((1920, 0, 1280, 720), 100, 10, 1) == (-1, -1, 0))
    check("nhận ra màn hình ảo",
          sources.is_virtual("Virtual Display Driver")
          and not sources.is_virtual("Generic PnP Monitor"))
    tray_src = (HERE / "tray_ui.py").read_text(encoding="utf-8")
    import parsec_vdd
    check("cửa sổ agent có nút cài màn hình mở rộng (bản tự cập nhật không có .bat)",
          "virtual_display.install()" in tray_src)
    script = parsec_vdd.install_script()
    check("bộ cài driver màn hình mở rộng kiểm chữ ký số trước khi chạy",
          "Get-AuthenticodeSignature" in script
          and script.index("Get-AuthenticodeSignature") < script.index("'/S'")
          and parsec_vdd.INSTALLER_URL.startswith("https://builds.parsec.app/"))
    check("chọn độ phân giải màn hình mở rộng hợp với điện thoại",
          parsec_vdd.pick_mode([(1920, 1080), (1920, 864), (2400, 1080)],
                               2400, 1080) == (1920, 864)
          and parsec_vdd.pick_mode([(1920, 1080), (1280, 720)], 2340, 1080)
          == (1280, 720))
    check("nhận ra màn hình Parsec và số thứ tự của nó",
          parsec_vdd.display_index(
              "\\\\?\\DISPLAY#PSCCDD0#5&1a2b&0&UID258#{e6f07b5f}") == 2
          and parsec_vdd.display_index("\\\\?\\DISPLAY#GSM5B08#x") is None)
    check("điện thoại mất kết nối thì rút màn hình mở rộng (sau một lúc chờ)",
          "self.vdd_release(delay=20)" in source and 'if kind == "vdd"' in source)
    check("agent nối lệnh nguồn và chạm màn hình phụ",
          'if kind == "sources"' in source and 'if kind == "pointer"' in source
          and "screen.capture, level, zoom, state, source, tiles" in source
          and "self._spawn(self.cursor_loop(ws))" in source)

    # --- Màn hình chờ: bài đang phát ---------------------------------------
    print("\n[Bài đang phát]")
    import now_playing
    check("đặt tên app phát nhạc dễ đọc",
          now_playing.app_name("Spotify.exe") == "Spotify"
          and now_playing.app_name("Microsoft.ZuneMusic_8wekyb3d8bbwe!Microsoft.ZuneMusic") == "Media Player"
          and now_playing.app_name("308046B0AF4A39CB") == "Firefox"
          and now_playing.app_name("") == "")
    check("agent gửi bài đang phát cho màn hình chờ",
          'if kind == "now_playing_watch"' in source
          and "agent._spawn(agent.now_playing_loop())" in source
          and "self.now_playing_soon()" in source)
    req = (HERE / "requirements.txt").read_text(encoding="utf-8")
    check("cài kèm thư viện đọc bài đang phát", "winrt-Windows.Media.Control" in req)

    # --- Ô mới: macro, URL, đoạn văn, hệ thống, OBS, plugin ----------------
    print("\n[Ô mới]")
    import actions
    plan = actions.plan_macro(["ctrl+c", "wait:250", "text:xin chào", "", "alt+tab"])
    check("macro nhiều bước: phím, chờ, gõ chữ",
          plan == [("keys", "ctrl+c"), ("wait", 250), ("text", "xin chào"),
                   ("keys", "alt+tab")])
    bad = 0
    for items in ([], ["wait:abc"], ["wait:10000"] * 7, ["a"] * 61):
        try:
            actions.plan_macro(items)
        except ValueError:
            bad += 1
    check("macro rỗng / chờ quá lâu / quá dài thì từ chối", bad == 4)
    check("ghi macro: tên phím và chèn bước chờ khi dừng tay",
          actions.combo_name({"shift", "ctrl"}, 0x50) == "ctrl+shift+p"
          and actions.combo_name(set(), 0x70) == "f1"
          and actions.events_to_steps([(0, "a"), (100, "b"), (900, "c")])
          == ["a", "b", "wait:800", "c"])
    check("ô trang web chỉ mở http/https",
          actions.safe_url("youtube.com") == "https://youtube.com"
          and actions.safe_url("file:///C:/Windows") is None
          and actions.safe_url("javascript:alert(1)") is None)
    check("tên tệp bố cục an toàn",
          actions.layout_name('Stream: "chính"/2') == "Stream chính2.hedeck"
          and actions.layout_name("..") == "Bố cục.hedeck")
    import system_ctl
    check("đổi loa ↔ tai nghe xoay vòng",
          system_ctl.next_device(["a", "b"], "a") == "b"
          and system_ctl.next_device(["a", "b"], "b") == "a"
          and system_ctl.next_device(["a", "b"], "x") == "a"
          and system_ctl.next_device([], "a") is None)
    check("độ sáng tăng giảm theo bước 10, trong 0..100",
          system_ctl.step_brightness(47, 10) == 60
          and system_ctl.step_brightness(5, -10) == 0
          and system_ctl.step_brightness(None, 10) == 60)
    import obs
    check("xác thực obs-websocket v5 đúng công thức",
          obs.auth_string("supersecretpassword",
                          "lM1GncleQOaCu9lT1yeUZhFYnqhsLLP1G5lAGo3ixaI=",
                          "+IxH4CnCiqpX1rM9scsNynZzbOe4KhDeYcTNS3PDaeY=")
          == "1Ct943GAT+6YQUUX47Ia/ncufilbe6+oD6lY+5kaCu4="
          and obs.timecode_seconds("01:02:03.500") == 3723)
    import plugins
    import web_ui
    pl = plugins.Plugins(log=lambda *a: None).load().listing()
    check("nạp plugin mẫu (chụp màn hình, Home Assistant)",
          {p["id"] for p in pl["plugins"]} >= {"chup_man_hinh", "home_assistant"}
          and not pl["errors"])
    for k in ("macro_record", "open_url", "text", "system", "system_watch",
              "obs_watch", "obs_config", "obs", "plugins", "plugin_run",
              "plugin_state", "layout_save", "layout_list", "layout_load",
              "icons", "blob_put", "blob_get", "blob_have"):
        if f'if kind == "{k}"' not in source:
            check(f"agent nối lệnh {k}", False)
            break
    else:
        check("agent nối các lệnh ô mới", True)
    check("sửa bố cục trên máy tính: chỉ máy này, đúng trang /bo-cuc",
          "web_ui.is_editor_origin(origin)" in source
          and web_ui.is_editor_origin("http://127.0.0.1:8787")
          and not web_ui.is_editor_origin("http://evil.example")
          and not web_ui.is_editor_origin("")
          and web_ui.is_loopback("127.0.0.1") and not web_ui.is_loopback("192.168.1.5")
          and (HERE / "editor" / "index.html").is_file())
    check("gửi bố cục sửa trên máy tính sang điện thoại",
          '"t": "layout_push"' in source and '"pc_rev"' in source)
    check("ảnh bìa bài đang phát", '"art"' in
          (HERE / "now_playing.py").read_text(encoding="utf-8"))
    for f in ("../.github/workflows/release.yml", "build_exe.bat"):
        txt = (HERE / f).read_text(encoding="utf-8")
        check(f"đóng gói kèm trang sửa bố cục và plugin ({pathlib.Path(f).name})",
              "editor;editor" in txt and "plugins;plugins" in txt)
    # Mọi file trong HeDeckAgent.zip đều phải có trong danh sách GO_CAI_DAT xoá.
    release = (HERE / "../.github/workflows/release.yml").read_text(encoding="utf-8")
    uninstall = (HERE / "go_cai_dat.ps1").read_text(encoding="utf-8")
    packed = set(re.findall(r"agent\\(?:dist\\)?([\w.]+\.(?:exe|bat|ps1|txt))", release))
    check("gói cài kèm GO_CAI_DAT.bat, file gỡ xoá đủ file trong gói",
          {"GO_CAI_DAT.bat", "go_cai_dat.ps1", "HeDeckAgent.exe"} <= packed
          and all(f'"{name}"' in uninstall for name in packed))

    # --- Bảo mật ----------------------------------------------------------
    print("\n[Bảo mật]")
    sec_src = (HERE / "security.py").read_text(encoding="utf-8")
    check("chặn IP ngoài mạng nội bộ", "def is_private_ip" in sec_src)
    check("kiểm tra chữ ký", "def verify_signature" in sec_src)
    check("chống gửi lại yêu cầu cũ", "def fresh_nonce" in sec_src)
    check("agent có kiểm tra IP khi mở kết nối",
          "self.guard.check(peer)" in source)

    print("\n" + "=" * 62)
    if FAILED:
        print(f"{len(FAILED)} mục HỎNG:")
        for name in FAILED:
            print(f"  - {name}")
        print("=" * 62)
        return 1
    print("Tất cả đều ổn.")
    print("=" * 62)
    return 0


if __name__ == "__main__":
    sys.exit(main())
