import '../state.dart';

/// Texts of the installer.
String st(String key) {
  final t = setupText[key];
  return t == null ? key : (app.lang == 'th' ? t.$1 : t.$2);
}

/// Thai and English.
const setupText = <String, (String, String)>{
  'lead': ('ใช้คอมพิวเตอร์ของคุณจากที่ไหนก็ได้ ภาพลื่น เบาเครื่อง และเข้ารหัสตลอดทาง', 'Use your computer from anywhere: smooth, light, and encrypted all the way.'),
  'control': ('ควบคุมจากระยะไกล', 'Remote control'),
  'controlInfo': ('เห็นหน้าจอ ใช้เมาส์และคีย์บอร์ดเหมือนนั่งอยู่หน้าเครื่อง', 'See the screen and use the mouse and keyboard as if you were there.'),
  'every': ('ใช้ได้ทุกระบบ', 'Every system'),
  'everyInfo': ('Windows, macOS, Linux และ Android ต่อหากันได้หมด', 'Windows, macOS, Linux and Android reach each other.'),
  'safe': ('ปลอดภัย', 'Safe'),
  'safeInfo': ('ต้องมีรหัสผ่านหรือกดยอมรับก่อนทุกครั้ง', 'Nobody gets in without a password or your consent.'),
  'send': ('ส่งไฟล์ได้ทันที', 'Send files at once'),
  'sendInfo': ('ส่งโฟลเดอร์ข้ามเครื่อง แชต และใช้คลิปบอร์ดร่วมกัน', 'Copy folders across, chat, and share the clipboard.'),
  'install': ('ติดตั้ง', 'Install'),
  'update': ('อัปเดต', 'Update'),
  'options': ('ตัวเลือก', 'Options'),
  'back': ('กลับ', 'Back'),
  'where': ('ติดตั้งไว้ที่', 'Install in'),
  'change': ('เปลี่ยน', 'Change'),
  'shortcut': ('วางทางลัดไว้บนเดสก์ท็อป', 'Put a shortcut on the desktop'),
  'everyone': ('ติดตั้งให้ทุกคนที่ใช้เครื่องนี้', 'Install for everyone who uses this computer'),
  'autostart': ('เปิดเมื่อเข้าสู่ระบบ เพื่อให้เข้าถึงเครื่องนี้ได้เสมอ', 'Start when I sign in, so this device can always be reached'),
  'installing': ('กำลังติดตั้ง…', 'Installing…'),
  'ready': ('พร้อมใช้งานแล้ว', 'Ready to use'),
  'readyInfo': ('ติดตั้ง IngUn Desk เรียบร้อย เริ่มเชื่อมต่อได้เลย', 'IngUn Desk is installed. Go ahead and connect.'),
  'launch': ('เปิด IngUn Desk', 'Open IngUn Desk'),
  'close': ('ปิด', 'Close'),
  'failed': ('ติดตั้งไม่สำเร็จ', 'The installation did not finish'),
  'macBlocked': ('macOS ไม่ให้อัปเดต กรุณาอนุญาต IngUn Desk ใน System Settings > Privacy & Security > App Management แล้วลองอีกครั้ง', 'macOS stopped the update. Allow IngUn Desk in System Settings > Privacy & Security > App Management, then try again.'),
  'demoTrip': ('ทริป', 'Trip'),
  'demoBeach': ('ทะเล', 'Beach'),
  'demoPlan': ('แผนเที่ยว', 'Travel plan'),
  'demoAsk': ('โน้ตบุ๊กที่บ้าน ขอควบคุมเครื่องนี้', 'Laptop at home wants to control this device'),
  'demoYes': ('ยอมรับ', 'Accept'),
  'minimize': ('ย่อหน้าต่าง', 'Minimize'),
};
