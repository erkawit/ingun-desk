// Tells the app where devices meet, so that this can move without a new
// version of the app. All of it is public; what devices say there is sealed.
//   MEET_URL, MEET_KEY           another Supabase project (its publishable key)
//   ACCOUNT_URL, ACCOUNT_KEY     another one for IngUn accounts, see server/account.sql
//   ACCOUNT_MAIL=1               it can send letters (custom SMTP), for forgotten passwords
//   TURN_KEY_ID, TURN_KEY_TOKEN  Cloudflare TURN, for networks without a direct way
const MEET = { url: "https://daflasetwiuabuqmjprn.supabase.co", key: "sb_publishable_52kgVYKLmhk_bJwV7hZspQ_DzjDO6mC" };
const ACCOUNT = { url: "https://jyqzeqbldhkpquamxilg.supabase.co", key: "sb_publishable_mhwahpWUvKDYvfcFXMjRnQ_7LAoDBcB" };
const STUN = { urls: ["stun:stun.cloudflare.com:3478", "stun:stun.l.google.com:19302"] };
const DAY = 86400;

async function turn({ TURN_KEY_ID: id, TURN_KEY_TOKEN: token }) {
  if (!id || !token) return [];
  try {
    const r = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${id}/credentials/generate-ice-servers`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ ttl: 2 * DAY }),
      signal: AbortSignal.timeout(4000)
    });
    if (!r.ok) throw new Error(`Cloudflare answered ${r.status}`);
    const { iceServers } = await r.json();
    return [iceServers].flat().filter(s => s.username);
  } catch (e) {
    console.error("turn:", e.message);
    return [];
  }
}

module.exports = async (req, res) => {
  const env = process.env, own = env.MEET_URL && env.MEET_KEY;
  const account = { ...(env.ACCOUNT_URL && env.ACCOUNT_KEY ? { url: env.ACCOUNT_URL, key: env.ACCOUNT_KEY } : ACCOUNT), mail: env.ACCOUNT_MAIL === "1" };
  res.setHeader("Cache-Control", "public, max-age=0, s-maxage=3600");
  res.status(200).json({ ...(own ? { url: env.MEET_URL, key: env.MEET_KEY } : MEET), ice: [STUN, ...await turn(env)], account });
};
