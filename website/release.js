// Single place for release facts.
// published: false hides every download link. Set it to true once the files are on the GitHub release.
{
const repo = "https://github.com/erkawit/ingun-desk", version = "1.0.1", files = v => `${repo}/releases/download/v${v}/`, at = files(version);
// The version of the Mac files. They are built last and can be a little behind.
const macVersion = "1.0.0", atMac = files(macVersion);
window.RELEASE = {
  published: true,
  repo, version,
  sums: at + "SHA256SUMS.txt",
  windows: { url: at + "IngUn-Desk-Setup.exe", portable: at + "IngUn-Desk-Portable.zip", requires: "Windows 10 (1809)+ 64-bit" },
  mac: { version: macVersion, url: atMac + "IngUn-Desk.dmg", pkg: atMac + "IngUn-Desk.pkg", requires: "macOS 12+, Apple silicon / Intel" },
  linux: { url: at + "IngUn-Desk-Setup.run", deb: at + "IngUn-Desk.deb", requires: "Ubuntu 22.04+ 64-bit" },
  android: { url: at + "IngUn-Desk.apk", requires: "Android 7+" }
};
}
