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
    ["ol", [T("เปิดไฟล์ APK แล้วอนุญาตให้เบราว์เซอร์ติดตั้งแอปถ้าเครื่องถาม", "Open the APK, and allow your browser to install apps if asked."), T("ใช้มือถือควบคุมคอมได้ทันที ไม่ต้องเปิดสิทธิ์พิเศษ Android จะถามเรื่องไฟล์เฉพาะตอนที่คุณเปิดหน้าโอนไฟล์", "The phone can control a computer right away, without any special permission. Android asks about files only when you open the file panel.")]]
  ]],
  ["connect", T("เชื่อมต่อ", "Connect"), [
    ["img", "home", T("หน้าหลักของ IngUn Desk", "The home page of IngUn Desk")],
    ["h", T("ด้วย ID และรหัสผ่าน", "With ID and password")],
    ["ol", [T("เครื่องปลายทาง: เปิด IngUn Desk แล้วดู ID 10 หลักกับรหัสผ่านครั้งเดียว", "On the other device: open IngUn Desk and find the 10-digit ID and the one-time password."), T("เครื่องของคุณ: พิมพ์ ID และรหัสผ่าน แล้วกด {{เชื่อมต่อ}}", "On your device: type the ID and the password, and press {{Connect}}.")]],
    ["h", T("ด้วยการขออนุญาต", "By asking")],
    ["p", T("พิมพ์ ID เว้นช่องรหัสผ่านว่างไว้ แล้วกด {{เชื่อมต่อ}} ทั้งสองเครื่องจะแสดงเลข 6 หลัก ให้คนที่เครื่องปลายทางตรวจว่าเลขตรงกัน เลือกสิ่งที่อนุญาต แล้วกด {{ยอมรับ}}", "Type the ID, leave the password empty and press {{Connect}}. Both devices then show 6 digits. The person at the other device checks that they match, picks what to allow, and accepts.")],
    ["h", T("ในเครือข่ายเดียวกัน", "On the same network")],
    ["p", T("เครื่องที่เปิด IngUn Desk อยู่จะขึ้นในรายการ ในเครือข่ายเดียวกัน คลิกเพื่อเชื่อมต่อ หรือพิมพ์ที่อยู่ IP แทน ID วิธีนี้ไม่ต้องใช้อินเทอร์เน็ต ถ้าไม่พบกัน ให้ไฟร์วอลล์อนุญาตพอร์ต 47820 ทั้ง TCP และ UDP", "Devices with IngUn Desk open appear in the list of your network. Click one, or type its IP address instead of an ID. This needs no internet. If the devices do not find each other, allow port 47820 for TCP and UDP in the firewall.")],
    ["h", T("เข้าเครื่องของคุณเองได้ตลอด", "Reach your own computer at any time")],
    ["ol", [T("ที่เครื่องนั้น กด {{ตั้งรหัสผ่าน}} ในหน้าหลัก แล้วตั้งรหัสผ่านของคุณเอง อย่างน้อย 8 ตัวอักษร", "On that computer, press {{Set}} on the home page and choose your own password of at least 8 characters."), T("ให้ติ๊กช่องเปิด IngUn Desk ทุกครั้งที่เข้าสู่ระบบไว้", "Keep the box ticked that starts IngUn Desk when you sign in."), T("ตั้งเครื่องไม่ให้หลับ เพราะเครื่องที่หลับอยู่เชื่อมต่อไม่ได้", "Keep it from going to sleep, because a sleeping computer cannot be reached.")]]
  ]],
  ["account", T("ID และบัญชี", "ID and account"), [
    ["h", T("ID ของเครื่อง", "The ID of a device")],
    ["p", T("แต่ละเครื่องมี ID ของตัวเอง ไม่ซ้ำกับเครื่องอื่น ลบแอปแล้วติดตั้งใหม่ก็ได้เลขเดิม เลขจะเปลี่ยนในกรณีนี้เท่านั้น", "Every device has an ID of its own. It stays the same when you remove the app and install it again. It changes only in these cases:")],
    ["table", [[T("ระบบ", "System"), T("ได้เลขใหม่เมื่อ", "New ID after")], [T("Windows และ Mac", "Windows and Mac"), T("เปลี่ยนเมนบอร์ด คอม Windows บางรุ่นที่ผู้ผลิตไม่ได้ใส่เลขประจำบอร์ดไว้ จะเปลี่ยนเมื่อลง Windows ใหม่ด้วย", "A new main board. On a few PCs whose maker left out the board's number, also a new installation of Windows")], [T("Linux", "Linux"), T("ลงระบบใหม่", "A new installation of the system")], [T("Android", "Android"), T("รีเซ็ตเครื่องเป็นค่าโรงงาน", "A factory reset")]]],
    ["h", T("บัญชี IngUn", "The IngUn account")],
    ["p", T("ไม่มีบัญชีก็ใช้ได้ครบทุกอย่าง แต่ถ้ามี รายการโปรด ชื่อที่ตั้งให้เครื่อง ประวัติ และเครื่องของคุณ จะตามไปทุกเครื่องที่เข้าสู่ระบบ บัญชีเดียวนี้ทำไว้ให้ใช้กับแอปอื่นของ IngUn ได้ด้วย", "Everything works without one. With an account, your favorites, the names you gave, your history and your own devices follow you wherever you sign in. The same account is made to serve other IngUn apps, too.")],
    ["ol", [T("กด {{เข้าสู่ระบบ}} ที่มุมล่างซ้าย บนมือถืออยู่ในเมนู", "Press {{Sign in}} at the bottom left. On a phone it is in the menu."), T("กด {{ยังไม่มีบัญชี สร้างใหม่}} แล้วใส่อีเมลกับรหัสผ่าน", "Press {{No account yet? Create one}} and enter your email address and a password."), T("เข้าสู่ระบบด้วยบัญชีเดียวกันในเครื่องอื่น", "Sign in with the same account on your other devices.")]],
    ["p", T("บัญชีไม่เก็บรหัสผ่านของเครื่องใดเลย คุณยังต้องใส่รหัสผ่านเมื่อเข้าแต่ละเครื่องครั้งแรก", "The account never keeps the password of a device. You still enter it the first time you connect.")]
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
    ["h", T("มือถือเป็นผู้ควบคุมเท่านั้น", "A phone only controls")],
    ["p", T("แอปบน Android ควบคุมคอม Windows, Mac และ Linux ได้ แต่ไม่มีใครเชื่อมต่อเข้ามาดูหรือควบคุมมือถือได้ ถ้ายังใช้รุ่น 1.0.0 ให้อัปเดต แล้วสิทธิ์การช่วยเหลือพิเศษของ IngUn Desk จะหายไปเอง", "The Android app controls computers with Windows, macOS and Linux, and nobody can connect to see or control the phone. If you still have version 1.0.0, update it, and the accessibility service of IngUn Desk goes away.")]
  ]],
  ["files", T("โอนไฟล์", "Files"), [
    ["img", "files", T("แผงโอนไฟล์", "The file panel")],
    ["ol", [T("กดปุ่มโอนไฟล์ในแถบด้านบน หรือกด {{โอนไฟล์}} ที่หน้าหลักถ้าไม่ต้องการดูหน้าจอ", "Press the files button in the top bar, or {{Files}} on the home page if you do not need the screen."), T("เปิดโฟลเดอร์ทั้งสองฝั่ง ซ้ายคือเครื่องนี้ ขวาคือเครื่องปลายทาง", "Open a folder on both sides. This device is on the left, the other one on the right."), T("ติ๊กไฟล์หรือโฟลเดอร์ แล้วกดปุ่มส่งด้านล่าง", "Tick files or folders, then press the button below the list to copy them.")]],
    ["p", T("ข้อความที่คัดลอกจะไปอยู่ในคลิปบอร์ดของอีกเครื่องด้วย ถ้าอนุญาตไว้ ส่วนไฟล์ให้ใช้แผงโอนไฟล์", "Text that you copy also lands in the clipboard of the other device, if allowed. For files, use the panel.")]
  ]],
  ["safety", T("ความปลอดภัย", "Security"), [
    ["ul", [T("อย่าให้ ID และรหัสผ่านกับคนที่โทรมาหาคุณก่อน ธนาคารและหน่วยงานรัฐไม่ขอควบคุมเครื่องของคุณ", "Never give your ID and password to someone who called you first. Banks and public offices do not ask to control your device."), T("รหัสผ่านครั้งเดียวใช้ได้แค่ครั้งเดียว แล้วแอปจะสร้างรหัสใหม่ให้เอง", "The one-time password opens once. Then the app makes a new one."), T("ปิด {{ให้เครื่องอื่นเชื่อมต่อมาได้}} เมื่อไม่ใช้", "Turn off {{Let other devices connect}} when you do not need it."), T("เลือกสิ่งที่อนุญาตได้แยกกัน ทั้งเมาส์ คลิปบอร์ด ไฟล์ และเสียง", "Allow the mouse, clipboard, files and sound one by one."), T("ให้สิทธิ์ไฟล์เฉพาะคนที่ไว้ใจ เพราะเปิดและส่งไฟล์ทุกไฟล์ที่บัญชีของคุณเข้าถึงได้", "Allow files only to people you trust. They can open and send any file that your account can.")]]
  ]],
  ["update", T("อัปเดต", "Updates"), [
    ["p", T("แอปตรวจหารุ่นใหม่เองและแสดงปุ่มเมื่อมี กด {{อัปเดต}} แล้วแอปจะดาวน์โหลด ตรวจไฟล์ และเปิดใหม่ ตรวจเองได้ใน {{ตั้งค่า}} หรือปิดการตรวจอัตโนมัติก็ได้", "The app looks for new versions by itself and shows a button. Press {{Update}}, and it downloads, checks the file and reopens. You can also check in {{Settings}}, or turn automatic checks off.")],
    ["p", T("ถ้าติดตั้งจาก .deb หรือใช้รุ่นพกพา แอปจะดาวน์โหลดให้แล้วเปิดไฟล์ให้คุณติดตั้งเอง", "With the .deb package or the portable version, the app downloads the file and shows it, and you install it yourself.")]
  ]],
  ["trouble", T("แก้ปัญหา", "Troubleshooting"), [
    ["h", T("เชื่อมต่อไม่ได้", "It does not connect")],
    ["ul", [T("ดูว่าทั้งสองเครื่องขึ้นว่า พร้อมให้เชื่อมต่อ", "See that both devices say they are ready."), T("เครือข่ายมือถือหรือองค์กรบางแห่งไม่ยอมให้สองเครื่องต่อกันตรง ลองเปลี่ยน Wi-Fi หรือใช้เครือข่ายเดียวกัน", "Some mobile and company networks do not let two devices connect directly. Try another Wi-Fi, or the same network."), T("ใส่รหัสผ่านผิดหลายครั้ง เครื่องปลายทางจะพักรับและเปลี่ยนรหัสครั้งเดียว ให้ดูรหัสใหม่", "After several wrong passwords, the other device pauses and changes its one-time password. Look up the new one.")]],
    ["h", T("เห็นภาพแต่ควบคุมไม่ได้", "You see the picture but cannot control it")],
    ["ul", [T("Windows: หน้าต่างขอสิทธิ์ผู้ดูแลและหน้าลงชื่อเข้าใช้ ต้องให้คนที่เครื่องนั้นกดเอง", "Windows: someone at that computer must answer administrator prompts and the sign-in screen."), T("Mac: เปิดสิทธิ์ Accessibility", "Mac: allow Accessibility.")]],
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
