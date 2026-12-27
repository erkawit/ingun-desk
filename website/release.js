// Single place for release facts.
// published: false hides every download link. Set it to true once the files are on the GitHub release.
{
const repo = "https://github.com/erkawit/ingun-desk", version = "1.0.0", at = `${repo}/releases/download/v${version}/`;
window.RELEASE = {
  published: false,
  repo, version,
  sums: at + "SHA256SUMS.txt",
  windows: { url: at + "IngUn-Desk-Setup.exe", portable: at + "IngUn-Desk-Portable.zip", requires: "Windows 10 (1809)+ 64-bit" },
  mac: { url: at + "IngUn-Desk.dmg", pkg: at + "IngUn-Desk.pkg", requires: "macOS 12+, Apple silicon / Intel" },
  linux: { url: at + "IngUn-Desk-Setup.run", deb: at + "IngUn-Desk.deb", requires: "Ubuntu 22.04+ 64-bit" },
  android: { url: at + "IngUn-Desk.apk", requires: "Android 7+" }
};
}
