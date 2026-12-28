{
const $ = id => document.getElementById(id), { L, start } = window.SITE, R = window.RELEASE;
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text !== undefined) e.textContent = text; return e };
const icon = k => { const s = document.createElementNS("http://www.w3.org/2000/svg", "svg"), u = document.createElementNS("http://www.w3.org/2000/svg", "use"); s.setAttribute("class", "i"); s.setAttribute("aria-hidden", "true"); u.setAttribute("href", "#i-" + k); s.append(u); return s };
const EN = {
  h1: "Your other computer, right in front of you",
  sub: "See the screen of another device and use its mouse and keyboard from anywhere. IngUn Desk connects Windows, Mac, Linux and Android with each other.",
  dev: "The app is built. The first release is being prepared for download.",
  cap: "Screenshots of the real app, connected to a sample computer, on mock-ups of the devices",
  t0: "What you can do with the other device",
  c1: "Connected in three steps", c2: "Open the app, type the ID and password of the other device, and press Connect. You are in. No password? Leave it empty to ask. Both devices show the same number to compare before the other side accepts.", c4: "An ID has 10 digits, belongs to one device only, and stays the same when you install the app again.", c3: "On the same network, the app finds nearby devices by itself, or you type an IP address. That works without internet, too.",
  k0: "Try it here (a simulation)",
  p1: "Control a computer from your phone, or a phone from your computer", p2: "Tap right where you want, or use the screen as a touchpad for precise pointing. Zoom and scroll with two fingers. Ctrl, Alt, Tab and the arrow keys sit above the keyboard.", p3: "When someone is to control your phone, Android asks you before the screen is shared, every time. A notification stays there to stop it.", p4: "Home on Android", p5: "Matching numbers mean the right device",
  f0: "All in one app", f1: "Files in both directions", f1b: "Two lists side by side. Pick files or whole folders, then send them over or bring them back.", f2: "Shared clipboard", f2b: "Copy text on one device and paste it on the other.", f3: "Chat while you work", f3b: "Write to each other without another app.", f4: "Hear the other device", f4b: "Sound comes from Windows and Linux. One click mutes it.", f5: "Several screens", f5b: "Switch between the monitors of the other computer.", f6: "Choose the picture", f6b: "Automatic, sharp, smooth or data saver. Change it at any time.",
  i1: "Easy to install, then it updates itself", i2: "The installer looks the same on Windows, Mac and Linux. Choose your options and press Install once.", i3: "The app tells you about a new version, downloads it, checks that it is the published file, and reopens when you press Update.",
  v0: "You open the door", v0b: "Nobody gets in without a password or your consent.", v6: "Beware of scams", v6b: "Banks, the police and public offices do not ask to control your device. Never give your ID or password to someone who called you first.", v7: "SHA-256 values for this version", v8: "Read the source code",
  v1: "Encrypted between the two devices", v1b: "Picture, sound, files and messages are encrypted from end to end. The server that helps the devices find each other cannot read them.", v2: "The password never travels", v2b: "The app proves that it knows the password without sending it. After several wrong guesses it stops answering for a while.", v3: "Matching numbers mean the right device", v3b: "Both devices show the same 6 digits. If they differ, decline.", v4: "Always see who is connected", v4b: "The app shows who is in control, and you can stop it at once. You choose whether they may use the mouse, files, clipboard or sound.", v5: "Works without an account", v5b: "The app sends us no usage data. We keep only your ID and a code computed from your machine, so that no two devices share an ID. If you create an account, it keeps device names, favorites and history, but never the password of a device.",
  d1: "Download IngUn Desk", d2: "Install it on both devices", w1: "Download the file and open it", w2: "If a blue warning appears, see how to open it the first time", w3: "Portable version, no installation (.zip)",
  k1: "Installer package (.pkg)", k2: "Open the .dmg file, then double-click the IngUn icon", k3: "Allow Screen Recording and Accessibility when the app asks, so that others can control this Mac", k4: "If your Mac blocks it, see how to open it the first time",
  l1: "Package for Debian and Ubuntu (.deb)", l2: "Allow the .run file to run as a program, then open it", l3: "Or type in a terminal:",
  a1: "Download the APK and tap to open it", a2: "If asked, allow your browser to install apps. You can turn this off again afterwards",
  o0: "If your computer warns you the first time", o1: "The warning appears because the installer does not have a publisher certificate from Microsoft or Apple yet. It does not mean a virus was found. Only open files you downloaded from this page.", o2: "Open the downloaded file once. When your Mac says it cannot be opened, press Done", o3: "Press the button below to open Privacy & Security. If your browser asks, allow it", o4: "Under Security, press Open Anyway. Scroll down if you do not see it. That button stays for about an hour after you try to open the file", o5: "Enter your Mac password, then open the app", o6: "Open Privacy & Security", o7: "This button works when you view this page on a Mac", o8: "If the button does nothing, open the Apple menu, choose System Settings, then Privacy & Security. On macOS 12, choose System Preferences, Security & Privacy, then General.", o9: "Open the installer. If a blue window says Windows protected your PC, press More info", o10: "Check that the file name is IngUn-Desk-Setup.exe, then press Run anyway", o11: "Follow the installer to the end", o12: "The windows shown are drawings. The real text can differ by system version and language.", dn: "One coffee buys this project a little more time...", db: "Donate with Buy Me a Coffee"
};

// [picture, Thai tab, English tab, Thai title, English title, Thai text, English text, [[label th, label en, value th, value en]...]]
const TOUR = [
  ["home", "หน้าหลัก", "Home", "ID ของคุณและเครื่องที่ใช้บ่อย อยู่หน้าเดียว", "Your ID and your devices on one page", "พิมพ์ ID กับรหัสผ่านแล้วเข้าได้ทันที ตั้งรหัสผ่านของคุณเองไว้เข้าเครื่องนี้เมื่อไรก็ได้ เข้าสู่ระบบด้วยบัญชี IngUn แล้วรายการโปรดกับประวัติจะตามไปทุกเครื่อง", "Type an ID and password and you are in. Set your own password to reach this device at any time. Sign in with an IngUn account, and your favorites and history follow you to every device.", [["รหัสผ่านครั้งเดียว", "One-time password", "เปลี่ยนได้ทุกเมื่อ", "Change it any time"], ["ID ของเครื่อง", "Your ID", "เลขเดิมตลอด", "Stays the same"], ["บัญชี IngUn", "IngUn account", "ไม่บังคับ", "Optional"]]],
  ["view", "ควบคุม", "Control", "ใช้งานเหมือนนั่งอยู่หน้าเครื่อง", "As if you were sitting there", "ภาพปรับตามความเร็วเน็ตเอง แถบด้านบนมีปุ่มเปลี่ยนคุณภาพ เลือกจอ ส่งปุ่มพิเศษ และขยายเต็มจอ", "The picture adapts to your connection. The bar at the top changes quality and screens, sends special keys and goes full screen.", [["คุณภาพภาพ", "Picture quality", "4 ระดับ", "4 levels"], ["แสดงความหน่วง", "Shows the delay", "ตลอดเวลา", "All the time"]]],
  ["files", "โอนไฟล์", "Files", "ส่งไฟล์โดยไม่ต้องออกจากหน้าจอ", "Move files without leaving the screen", "ซ้ายคือเครื่องของคุณ ขวาคืออีกเครื่อง ติ๊กไฟล์หรือโฟลเดอร์แล้วกดส่ง", "Your device is on the left, the other one on the right. Tick files or folders and send.", [["ส่งทั้งโฟลเดอร์", "Whole folders", "ได้", "Yes"], ["ทิศทาง", "Direction", "ไปและกลับ", "Both ways"]]],
  ["chat", "แชต", "Chat", "คุยกันระหว่างช่วยแก้ปัญหา", "Talk while you help", "ข้อความอยู่ข้างหน้าจอ และหายไปเมื่อเลิกเชื่อมต่อ", "Messages sit beside the screen and disappear when you disconnect.", [["เก็บข้อความ", "Messages are kept", "เฉพาะระหว่างเชื่อมต่อ", "Only while connected"]]],
  ["settings", "ตั้งค่า", "Settings", "กำหนดว่าคนอื่นทำอะไรได้บ้าง", "Decide what others may do", "เปิดหรือปิดเมาส์ คลิปบอร์ด ไฟล์ และเสียงแยกกัน ตั้งรหัสผ่านถาวรสำหรับเครื่องของคุณเอง และเลือกโทนมืดหรือสว่าง", "Allow the mouse, clipboard, files and sound one by one. Set a permanent password for your own devices, and pick dark or light.", [["ภาษา", "Languages", "ไทย อังกฤษ", "Thai, English"], ["โทนสี", "Themes", "มืดและสว่าง", "Dark and light"]]]
];
let scene = 0;
const show = (i, focus) => {
  scene = i; const [img, , , t1, t2, p1, p2, facts] = TOUR[i];
  [...$("tabs").children].forEach((b, n) => { b.setAttribute("aria-selected", n === i); b.tabIndex = n === i ? 0 : -1; if (n === i && focus) b.focus() });
  $("frame").setAttribute("aria-labelledby", "tab" + i);
  $("frame").replaceChildren(...["light", "dark"].map(t => { const m = new Image(1600, 1000); m.className = t === "light" ? "lt" : "dk"; m.loading = "lazy"; m.alt = "IngUn Desk: " + L(t1, t2); m.src = `img/${img}-${t}.webp`; return m }));
  $("tt").textContent = L(t1, t2); $("tp").textContent = L(p1, p2);
  $("tk").replaceChildren(...facts.map(([a, b, v, w]) => { const r = el("div"); r.append(el("dt", "", L(a, b)), el("dd", "", L(v, w))); return r }));
};
$("tabs").onkeydown = e => { const d = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (d) { e.preventDefault(); show((scene + d + TOUR.length) % TOUR.length, true) } };

// The two pretended devices: 0 at rest, 1 asking, 2 connected.
let step = 0, number = "482 915";
const press = (text, to, cls) => { const b = el("button", cls, text); b.type = "button"; b.onclick = () => { step = to; if (to === 1) number = String(Math.floor(Math.random() * 1e6)).padStart(6, "0").replace(/(...)/, "$1 "); demo(true) }; return b };
const demo = moved => {
  const me = [el("small", "", L("เครื่องของคุณ", "Your device"))], them = [el("small", "", L("เครื่องที่จะควบคุม", "The device to control"))];
  if (step === 0) {
    me.push(el("b", "", L("พิมพ์ ID แล้วขออนุญาต", "Type the ID, then ask")), el("span", "id", "225 657 4536"), press(L("ขออนุญาตเชื่อมต่อ", "Ask to connect"), 1));
    them.push(el("b", "", L("ID ของเครื่องนี้", "ID of this device")), el("span", "id", "225 657 4536"));
  } else if (step === 1) {
    me.push(el("b", "", L("รออีกเครื่องกดยอมรับ", "Waiting for the other side")), el("span", "num", number));
    them.push(el("b", "", L("มีคนขอควบคุมเครื่องนี้ เลขตรงกันไหม", "Someone asks to control this device. Do the numbers match?")), el("span", "num", number), press(L("ยอมรับ", "Accept"), 2), press(L("ปฏิเสธ", "Decline"), 0, "no"));
  } else {
    me.push(el("b", "", L("เห็นหน้าจออีกเครื่องแล้ว", "You see the other screen")), el("span", "live"));
    them.push(el("b", "", L("กำลังถูกควบคุม", "Being controlled")), el("span", "", L("กดหยุดได้ตลอดเวลา", "Stop it whenever you like")), press(L("หยุด", "Stop"), 0));
  }
  $("me").replaceChildren(...me); $("them").replaceChildren(...them);
  if (moved) $("demo").querySelector("button")?.focus({ preventScroll: true });
};
$("demo").setAttribute("aria-live", "polite");

const SYSTEMS = [["windows", "Windows"], ["mac", "Mac"], ["linux", "Linux"], ["android", "Android"]];
const button = (box, key, name) => {
  let e;
  if (R.published) { e = el("a", "btn"); e.href = R[key].url; e.append(icon("down"), box === "herodl" ? name : L("ดาวน์โหลด", "Download")); e.setAttribute("aria-label", L("ดาวน์โหลดสำหรับ ", "Download for ") + name) }
  else { e = el("p", "wait"); e.append(icon("clock"), L("กำลังเตรียมไฟล์", "Being prepared")) }
  $(box).append(e);
};
const optional = (id, url) => { $(id).hidden = !R.published; $(id).firstElementChild.href = url };
start(EN, ["IngUn Desk | รีโมตเดสก์ท็อปสำหรับ Windows, Mac, Linux และ Android", "IngUn Desk | Remote desktop for Windows, Mac, Linux and Android"], () => {
  $("herodl").replaceChildren(); $("dev").hidden = R.published;
  if (R.published) SYSTEMS.forEach(([k, n]) => button("herodl", k, n));
  for (const [k, n] of SYSTEMS) {
    $("d-" + k).replaceChildren(); button("d-" + k, k, n);
    $("m-" + k).textContent = [R.published && L("รุ่น ", "Version ") + R.version, R[k].size, R[k].requires].filter(Boolean).join(", ");
  }
  optional("a-portable", R.windows.portable); optional("a-pkg", R.mac.pkg); optional("a-deb", R.linux.deb);
  $("sums").href = R.sums; $("sums").hidden = !R.published;
  const onMac = /^Mac/.test(navigator.platform) && !navigator.maxTouchPoints; // iPads also report a Mac
  $("macnote").hidden = onMac; if (!onMac) { $("macset").removeAttribute("href"); $("macset").setAttribute("aria-disabled", "true") }
  $("tabs").replaceChildren(...TOUR.map((s, i) => { const b = el("button", "", L(s[1], s[2])); b.type = "button"; b.id = "tab" + i; b.setAttribute("role", "tab"); b.setAttribute("aria-controls", "frame"); b.onclick = () => show(i, true); return b }));
  show(scene); demo();
});
}
