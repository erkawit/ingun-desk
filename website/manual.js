{
const { L, start } = window.SITE, $ = id => document.getElementById(id);
const el = (tag, text) => { const e = document.createElement(tag); if (text !== undefined) e.append(...rich(text)); return e };
// {{Connect}} is a button in the app, [[Esc]] a key.
const rich = s => s.split(/(\{\{.+?\}\}|\[\[.+?\]\])/).map(x => { const m = /^(?:\{\{(.+)\}\}|\[\[(.+)\]\])$/.exec(x); if (!m) return x; const e = document.createElement(m[1] ? "strong" : "kbd"); e.textContent = m[1] || m[2]; return e });

// Each chapter: id, [Thai, English] title, and its parts: p, h, ol, ul, img or table. Write only about what the published version does.
const T = (th, en) => ({ th, en });
const CHAPTERS = [
  ["install", T("ติดตั้ง", "Install"), [
    ["p", T("ติดตั้ง IngUn Desk ทั้งเครื่องที่ใช้ควบคุมและเครื่องที่จะถูกควบคุม", "Install IngUn Desk on the device you control from and on the one you want to control.")],
    ["h", T("Windows", "Windows")],
    ["ol", [T("ดาวน์โหลด IngUn-Desk-Setup.exe แล้วเปิด", "Download IngUn-Desk-Setup.exe and open it."), T("ถ้ามีหน้าต่างสีน้ำเงินเตือน กด More info แล้วกด Run anyway", "If a blue warning appears, press More info, then Run anyway."), T("กด {{ตัวเลือก}} ถ้าต้องการเปลี่ยนโฟลเดอร์ หรือให้เปิดเมื่อเข้าสู่ระบบ แล้วกด {{ติดตั้ง}}", "Press {{Options}} to change the folder or to start the app when you sign in. Then press {{Install}}.")]],
    ["h", T("Mac", "Mac")],
    ["ol", [T("เปิดไฟล์ .dmg แล้วดับเบิลคลิกไอคอน IngUn", "Open the .dmg file and double-click the IngUn icon."), T("ถ้า Mac ไม่ให้เปิด ไปที่ System Settings, Privacy & Security แล้วกด Open Anyway", "If your Mac blocks it, go to System Settings, Privacy & Security, and press Open Anyway."), T("ถ้าจะให้คนอื่นควบคุม Mac เครื่องนี้ เปิดสิทธิ์ Screen Recording และ Accessibility ให้ IngUn Desk แล้วเปิดแอปใหม่ หลังอัปเดตแอป macOS อาจให้เปิดสิทธิ์อีกครั้ง", "If others are to control this Mac, allow Screen Recording and Accessibility for IngUn Desk, then reopen the app. After an update of the app, macOS may ask for these again.")]],
    ["h", T("Linux", "Linux")],
    ["ul", [T("Debian และ Ubuntu: เปิดไฟล์ .deb ด้วยโปรแกรมติดตั้งของเครื่อง", "Debian and Ubuntu: open the .deb file with your system's installer."), T("ระบบอื่น: พิมพ์ [[sh IngUn-Desk-Setup.run]] ในเทอร์มินัล ติดตั้งให้เฉพาะคุณ ไม่ต้องใช้รหัสผ่านผู้ดูแล", "Other systems: type [[sh IngUn-Desk-Setup.run]] in a terminal. It installs for you alone and needs no administrator password."), T("ต้องมี PulseAudio หรือ PipeWire ทำงานอยู่ ซึ่งเดสก์ท็อปส่วนใหญ่มีให้แล้ว", "PulseAudio or PipeWire must be running, as on most desktops.")]],
    ["h", T("Android", "Android")],
    ["ol", [T("เปิดไฟล์ APK แล้วอนุญาตให้เบราว์เซอร์ติดตั้งแอปถ้าเครื่องถาม", "Open the APK, and allow your browser to install apps if asked."), T("ถ้าจะให้คนอื่นแตะและพิมพ์บนมือถือเครื่องนี้ เปิด IngUn Desk ในการตั้งค่า การช่วยเหลือพิเศษ ของ Android", "If others are to tap and type on this phone, turn on IngUn Desk in Android's Accessibility settings.")]]
  ]],
  ["connect", T("เชื่อมต่อ", "Connect"), [
    ["img", "home", T("หน้าหลักของ IngUn Desk", "The home page of IngUn Desk")],
    ["h", T("ด้วย ID และรหัสผ่าน", "With ID and password")],
    ["ol", [T("เครื่องปลายทาง: เปิด IngUn Desk แล้วดู ID 9 หลักกับรหัสผ่านครั้งเดียว", "On the other device: open IngUn Desk and find the 9-digit ID and the one-time password."), T("เครื่องของคุณ: พิมพ์ ID แล้วกด {{เชื่อมต่อ}}", "On your device: type the ID and press {{Connect}}."), T("ใส่รหัสผ่าน แล้วกด {{เชื่อมต่อ}} อีกครั้ง", "Enter the password and press {{Connect}} again.")]],
    ["h", T("ด้วยการขออนุญาต", "By asking")],
    ["p", T("กด {{ขออนุญาตแทน}} ในหน้าต่างรหัสผ่าน ทั้งสองเครื่องจะแสดงเลข 6 หลัก ให้คนที่เครื่องปลายทางตรวจว่าเลขตรงกัน เลือกสิ่งที่อนุญาต แล้วกด {{ยอมรับ}}", "Choose to ask instead in the password window. Both devices then show 6 digits. The person at the other device checks that they match, picks what to allow, and accepts.")],
    ["h", T("ในเครือข่ายเดียวกัน", "On the same network")],
    ["p", T("เครื่องที่เปิด IngUn Desk อยู่จะขึ้นในรายการ ในเครือข่ายเดียวกัน คลิกเพื่อเชื่อมต่อ หรือพิมพ์ที่อยู่ IP แทน ID วิธีนี้ไม่ต้องใช้อินเทอร์เน็ต ถ้าไม่พบกัน ให้ไฟร์วอลล์อนุญาตพอร์ต 47820 ทั้ง TCP และ UDP", "Devices with IngUn Desk open appear in the list of your network. Click one, or type its IP address instead of an ID. This needs no internet. If the devices do not find each other, allow port 47820 for TCP and UDP in the firewall.")],
    ["h", T("เข้าเครื่องของคุณเองได้ตลอด", "Reach your own computer at any time")],
    ["ol", [T("ที่เครื่องนั้น เปิด {{ตั้งค่า}} แล้วตั้ง {{รหัสผ่านถาวร}}", "On that computer, open {{Settings}} and set a {{Permanent password}}."), T("เปิด {{เปิดเมื่อเข้าสู่ระบบ}} และ {{ทำงานต่อเมื่อปิดหน้าต่าง}}", "Turn on {{Start when you sign in}} and {{Keep running when the window is closed}}."), T("ตั้งเครื่องไม่ให้หลับ เพราะเครื่องที่หลับอยู่เชื่อมต่อไม่ได้", "Keep it from going to sleep, because a sleeping computer cannot be reached.")]]
  ]],
  ["control", T("ควบคุม", "Control"), [
    ["img", "view", T("หน้าจอของอีกเครื่องใน IngUn Desk", "The other screen in IngUn Desk")],
    ["p", T("คลิกที่ภาพแล้วใช้เมาส์และคีย์บอร์ดได้เลย แถบด้านบนมีเครื่องมือดังนี้", "Click the picture, then use your mouse and keyboard. The bar at the top holds these tools:")],
    ["table", [[T("เครื่องมือ", "Tool"), T("ใช้ทำอะไร", "What it does")], [T("คุณภาพภาพ", "Picture quality"), T("อัตโนมัติ คมชัด ลื่น หรือประหยัดเน็ต", "Automatic, sharp, smooth or data saver")], [T("ปุ่มพิเศษ", "Special keys"), T("สลับหน้าต่าง เปิดตัวจัดการงาน ล็อกเครื่อง และพิมพ์ข้อความจากคลิปบอร์ด", "Switch windows, open the task manager, lock the device, and type the text of your clipboard")], [T("โอนไฟล์ และ แชต", "Files and chat"), T("เปิดแผงด้านขวา", "Open a panel on the right")], [T("เสียง", "Sound"), T("เปิดหรือปิดเสียงของอีกเครื่อง", "Turn the sound of the other device on or off")], [T("ดูอย่างเดียว", "View only"), T("ไม่ส่งเมาส์และคีย์บอร์ดของคุณ", "Keeps your mouse and keyboard to yourself")], [T("เต็มจอ", "Full screen"), T("ให้ภาพเต็มหน้าจอ", "Fills your screen with the picture")]]],
    ["p", T("เมื่อใช้ Mac กับระบบอื่น แอปสลับ [[Ctrl]] กับ [[Command]] ให้เอง ปิดได้ในการตั้งค่า", "Between a Mac and another system, the app swaps [[Ctrl]] and [[Command]] for you. You can turn this off in the settings.")]
  ]],
  ["phone", T("ใช้บนมือถือ", "On a phone"), [
    ["h", T("ควบคุมคอมจากมือถือ", "Control a computer from a phone")],
    ["table", [[T("ท่าทาง", "Gesture"), T("ผลลัพธ์", "Result")], [T("แตะ", "Tap"), T("คลิก", "Click")], [T("แตะค้าง", "Press and hold"), T("คลิกขวา", "Right-click")], [T("เลื่อนสองนิ้ว", "Two fingers up or down"), T("เลื่อนหน้า", "Scroll")], [T("กางหรือหุบสองนิ้ว", "Pinch"), T("ซูมภาพ", "Zoom the picture")]]],
    ["p", T("กดปุ่มโหมดเพื่อเปลี่ยนระหว่างแตะตรงจุดกับใช้จอเป็นทัชแพด ปุ่มคีย์บอร์ดจะเปิดคีย์บอร์ดของมือถือพร้อมแถว [[Ctrl]] [[Alt]] [[Tab]] และปุ่มลูกศร", "The mode button switches between tapping where you point and using the screen as a touchpad. The keyboard button opens your phone's keyboard with a row of [[Ctrl]], [[Alt]], [[Tab]] and arrow keys.")],
    ["h", T("ให้คนอื่นควบคุมมือถือ", "Let others control your phone")],
    ["p", T("Android จะถามก่อนแชร์หน้าจอทุกครั้ง แม้ใช้รหัสผ่านถาวร จึงต้องมีคนอยู่ที่มือถือ กดหยุดได้จากแถบแจ้งเตือน", "Android asks before every screen share, even with a permanent password, so someone must be at the phone. Stop it from the notification.")]
  ]],
  ["files", T("โอนไฟล์", "Files"), [
    ["img", "files", T("แผงโอนไฟล์", "The file panel")],
    ["ol", [T("กดปุ่มโอนไฟล์ในแถบด้านบน หรือกด {{โอนไฟล์}} ที่หน้าหลักถ้าไม่ต้องการดูหน้าจอ", "Press the files button in the top bar, or {{Files}} on the home page if you do not need the screen."), T("เปิดโฟลเดอร์ทั้งสองฝั่ง ซ้ายคือเครื่องนี้ ขวาคือเครื่องปลายทาง", "Open a folder on both sides. This device is on the left, the other one on the right."), T("ติ๊กไฟล์หรือโฟลเดอร์ แล้วกดปุ่มส่งด้านล่าง", "Tick files or folders, then press the button below the list to copy them.")]],
    ["p", T("ข้อความที่คัดลอกจะไปอยู่ในคลิปบอร์ดของอีกเครื่องด้วย ถ้าอนุญาตไว้ ส่วนไฟล์ให้ใช้แผงโอนไฟล์", "Text that you copy also lands in the clipboard of the other device, if allowed. For files, use the panel.")]
  ]],
  ["safety", T("ความปลอดภัย", "Security"), [
    ["ul", [T("อย่าให้ ID และรหัสผ่านกับคนที่โทรมาหาคุณก่อน ธนาคารและหน่วยงานรัฐไม่ขอควบคุมเครื่องของคุณ", "Never give your ID and password to someone who called you first. Banks and public offices do not ask to control your device."), T("กดรีเฟรชข้างรหัสผ่านครั้งเดียวเมื่อช่วยกันเสร็จ", "Press refresh next to the one-time password when the help is over."), T("ปิด {{ให้เครื่องอื่นเชื่อมต่อมาได้}} เมื่อไม่ใช้", "Turn off {{Let other devices connect}} when you do not need it."), T("เลือกสิ่งที่อนุญาตได้แยกกัน ทั้งเมาส์ คลิปบอร์ด ไฟล์ และเสียง", "Allow the mouse, clipboard, files and sound one by one.")]]
  ]],
  ["update", T("อัปเดต", "Updates"), [
    ["p", T("แอปตรวจหารุ่นใหม่เองและแสดงปุ่มเมื่อมี กด {{อัปเดต}} แล้วแอปจะดาวน์โหลด ตรวจไฟล์ และเปิดใหม่ ตรวจเองได้ใน {{ตั้งค่า}} หรือปิดการตรวจอัตโนมัติก็ได้", "The app looks for new versions by itself and shows a button. Press {{Update}}, and it downloads, checks the file and reopens. You can also check in {{Settings}}, or turn automatic checks off.")],
    ["p", T("ถ้าติดตั้งจาก .deb หรือใช้รุ่นพกพา แอปจะดาวน์โหลดให้แล้วเปิดไฟล์ให้คุณติดตั้งเอง", "With the .deb package or the portable version, the app downloads the file and shows it, and you install it yourself.")]
  ]],
  ["trouble", T("แก้ปัญหา", "Troubleshooting"), [
    ["h", T("เชื่อมต่อไม่ได้", "It does not connect")],
    ["ul", [T("ดูว่าทั้งสองเครื่องขึ้นว่า พร้อมให้เชื่อมต่อ", "See that both devices say they are ready."), T("เครือข่ายมือถือหรือองค์กรบางแห่งไม่ยอมให้สองเครื่องต่อกันตรง ลองเปลี่ยน Wi-Fi หรือใช้เครือข่ายเดียวกัน", "Some mobile and company networks do not let two devices connect directly. Try another Wi-Fi, or the same network."), T("ใส่รหัสผ่านผิดหลายครั้ง เครื่องปลายทางจะพักรับและเปลี่ยนรหัสครั้งเดียว ให้ดูรหัสใหม่", "After several wrong passwords, the other device pauses and changes its one-time password. Look up the new one.")]],
    ["h", T("เห็นภาพแต่ควบคุมไม่ได้", "You see the picture but cannot control it")],
    ["ul", [T("Windows: หน้าต่างขอสิทธิ์ผู้ดูแลและหน้าลงชื่อเข้าใช้ ต้องให้คนที่เครื่องนั้นกดเอง", "Windows: someone at that computer must answer administrator prompts and the sign-in screen."), T("Mac: เปิดสิทธิ์ Accessibility", "Mac: allow Accessibility."), T("Android: เปิดบริการช่วยเหลือพิเศษของ IngUn Desk", "Android: turn on the accessibility service of IngUn Desk.")]],
    ["h", T("ไม่ได้ยินเสียง", "There is no sound")],
    ["p", T("ส่งเสียงได้จาก Windows และ Linux เท่านั้น", "Only Windows and Linux send their sound.")]
  ]]
];
const make = ([kind, a, b]) => {
  const w = t => L(t.th, t.en);
  if (kind === "p") return [el("p", w(a))];
  if (kind === "h") return [el("h3", w(a))];
  if (kind === "img") return ["light", "dark"].map(t => { const m = new Image(1600, 1000); m.className = t === "light" ? "lt" : "dk"; m.loading = "lazy"; m.alt = w(b); m.src = `img/${a}-${t}.webp`; return m });
  const box = el(kind);
  if (kind === "table") a.forEach((row, i) => { const r = el("tr"); r.append(...row.map(c => el(i ? "td" : "th", w(c)))); box.append(r) });
  else box.append(...a.map(x => el("li", w(x))));
  return [box];
};
start({}, ["คู่มือใช้งาน IngUn Desk", "IngUn Desk user guide"], () => {
  $("toc").setAttribute("aria-label", L("สารบัญ", "Contents"));
  $("toc").replaceChildren(...CHAPTERS.map(([id, t]) => { const a = el("a", L(t.th, t.en)); a.href = "#" + id; return a }));
  $("text").replaceChildren(el("h1", L("คู่มือใช้งาน", "User guide")), ...CHAPTERS.map(([id, t, parts]) => { const s = el("section"); s.id = id; s.append(el("h2", L(t.th, t.en)), ...parts.flatMap(make)); return s }));
  if (location.hash) document.getElementById(location.hash.slice(1))?.scrollIntoView();
});
}
