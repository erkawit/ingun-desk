// Creates an IngUn account that can be used at once. Supabase's own sign-up
// insists on a letter to confirm the address, and its built-in mail reaches
// only the project's team. With a mail server of its own (custom SMTP), turn
// this off and let the app use auth/v1/signup.
const say = (status: number, error_code?: string) =>
  new Response(JSON.stringify(error_code ? { error_code } : {}), { status, headers: { "Content-Type": "application/json" } });

Deno.serve(async (q: Request) => {
  if (q.method !== "POST") return say(405, "method");
  const base = Deno.env.get("SUPABASE_URL")!;
  const key = JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default;
  const post = (path: string, body: unknown) =>
    fetch(`${base}/${path}`, { method: "POST", headers: { apikey: key, "Content-Type": "application/json" }, body: JSON.stringify(body) });
  try {
    const { email, password } = await q.json();
    if (typeof email !== "string" || email.length > 200 || !/^\S+@\S+\.\S+$/.test(email)) return say(400, "email_address_invalid");
    if (typeof password !== "string" || password.length < 8 || password.length > 72) return say(400, "weak_password");
    const who = q.headers.get("cf-connecting-ip") ?? q.headers.get("x-forwarded-for") ?? "";
    const may = await post("rest/v1/rpc/may_sign_up", { p_who: who });
    if (!may.ok) return console.error("may_sign_up:", may.status, await may.text()), say(500, "unexpected");
    if (await may.json() !== true) return say(429, "over_request_rate_limit");
    const made = await post("auth/v1/admin/users", { email, password, email_confirm: true });
    if (made.ok) return say(200);
    const why = await made.json().catch(() => ({}));
    console.error("admin/users:", made.status, why.error_code);
    return say(made.status, why.error_code ?? "unexpected");
  } catch (e) {
    console.error(String(e));
    return say(400, "bad_json");
  }
});
