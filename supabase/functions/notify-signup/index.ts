// 가입 신청이 들어오면 알림을 켠 관리자 기기에 웹 푸시를 보낸다.
// 데이터베이스 트리거만 부를 수 있도록 x-hook-secret을 확인한다.
// 내용 없는 푸시라 신청자의 정보는 밖으로 나가지 않고, 문구는 sw.js가 정한다.
import postgres from "npm:postgres@3.4.5";

const sql = postgres(Deno.env.get("SUPABASE_DB_URL")!, { prepare: false, max: 1 });
const SITE = "https://myunghyun08.github.io/num/";
const EC = { name: "ECDSA", namedCurve: "P-256" };

const b64url = (data: ArrayBuffer | Uint8Array) =>
  btoa(String.fromCharCode(...new Uint8Array(data))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const encode = (value: unknown) => b64url(new TextEncoder().encode(JSON.stringify(value)));

async function loadKeys() {
  let [row] = await sql`select private_jwk, public_key from private.push_config`;
  if (!row.private_jwk) {
    const pair = await crypto.subtle.generateKey(EC, true, ["sign", "verify"]) as CryptoKeyPair;
    const jwk = await crypto.subtle.exportKey("jwk", pair.privateKey);
    const pub = b64url(await crypto.subtle.exportKey("raw", pair.publicKey));
    await sql`update private.push_config set private_jwk = ${sql.json(jwk as never)}, public_key = ${pub} where private_jwk is null`;
    [row] = await sql`select private_jwk, public_key from private.push_config`;
  }
  const key = await crypto.subtle.importKey("jwk", row.private_jwk, EC, false, ["sign"]);
  return { key, pub: row.public_key as string };
}

async function send(endpoint: string, key: CryptoKey, pub: string) {
  const claims = { aud: new URL(endpoint).origin, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: SITE };
  const unsigned = `${encode({ typ: "JWT", alg: "ES256" })}.${encode(claims)}`;
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(unsigned));
  const res = await fetch(endpoint, {
    method: "POST",
    headers: { TTL: "86400", Urgency: "high", Authorization: `vapid t=${unsigned}.${b64url(sig)}, k=${pub}` },
    signal: AbortSignal.timeout(10000),
  });
  if (res.status === 404 || res.status === 410) {
    await sql`delete from public.push_subscriptions where endpoint = ${endpoint}`;
  } else if (!res.ok) {
    console.error("push failed", new URL(endpoint).host, res.status, await res.text());
  }
  return res.status;
}

Deno.serve(async (req) => {
  const [config] = await sql`select hook_secret from private.push_config`;
  if (req.method !== "POST" || req.headers.get("x-hook-secret") !== config.hook_secret) {
    return new Response("forbidden", { status: 403 });
  }
  const { key, pub } = await loadKeys();
  const subs = await sql`
    select s.endpoint from public.push_subscriptions s
    join public.profiles p on p.id = s.user_id
    where p.is_admin and p.status = 'approved'`;
  const results = await Promise.allSettled(subs.map((s) => send(s.endpoint, key, pub)));
  return Response.json(results.map((r) => r.status === "fulfilled" ? r.value : String(r.reason)));
});
