// ABA PayWay សម្រាប់ Ads Adviser POS (Supabase Edge Function ឈ្មោះ payway)
// ដាក់តម្លៃសម្ងាត់ក្នុង Supabase > Edge Functions > Secrets។ កុំសរសេរក្នុង file នេះ៖
//   PAYWAY_MERCHANT_ID   Merchant ID ពី ABA
//   PAYWAY_API_KEY       API key ពី ABA
//   PAYWAY_MODE          sandbox ឬ live (ទុកទទេ = sandbox)
//   PAYWAY_RSA_PUBLIC_KEY  RSA public key ពី ABA (ត្រូវការតែសម្រាប់សងប្រាក់វិញ)
// ត្រូវបិទ "Verify JWT" ព្រោះ ABA ហៅមកដោយគ្មាន token។ function នេះពិនិត្យសិទ្ធិដោយខ្លួនឯង។
import { constants, createPublicKey, publicEncrypt } from "node:crypto";
import { Buffer } from "node:buffer";

const env = (k) => Deno.env.get(k) ?? "";
const key1 = (json, old) => {
  try {
    const o = JSON.parse(env(json));
    return o.default ?? Object.values(o)[0] ?? env(old);
  } catch {
    return env(old);
  }
};
const DOMAIN = /domain|whitelist/i; // លេខ 6 អាចមានន័យថា domain មិនទាន់អនុញ្ញាត
const LIFE = 1440; // QR ប្រើបាន 24 ម៉ោង (នាទី)
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info, x-region",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (b, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...CORS, "Content-Type": "application/json" } });
class Stop extends Error {
  constructor(code, detail = "") {
    super(code);
    this.code = code;
    this.detail = String(detail).slice(0, 200);
  }
}

function conf() {
  const live = env("PAYWAY_MODE").trim().toLowerCase() === "live";
  return {
    id: env("PAYWAY_MERCHANT_ID").trim(),
    key: env("PAYWAY_API_KEY").trim(),
    rsa: env("PAYWAY_RSA_PUBLIC_KEY").trim(),
    test: !live,
    base: live ? "https://checkout.payway.com.kh" : "https://checkout-sandbox.payway.com.kh",
  };
}
const b64 = (s) => btoa(String.fromCharCode(...new TextEncoder().encode(s)));
async function sign(text, key) {
  const te = new TextEncoder(), k = await crypto.subtle.importKey("raw", te.encode(key), { name: "HMAC", hash: "SHA-512" }, false, ["sign"]);
  return btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.sign("HMAC", k, te.encode(text)))));
}
const reqTime = () => new Date().toISOString().replace(/\D/g, "").slice(0, 14); // UTC YYYYMMDDHHmmss

async function payway(c, path, body) {
  return await post(`${c.base}/api/payment-gateway/v1/payments/${path}`, body);
}
async function post(url, body) {
  let r;
  try {
    r = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(15000),
    });
  } catch {
    throw new Stop("network");
  }
  const t = await r.text();
  try {
    return JSON.parse(t);
  } catch {
    throw new Stop("reply", r.status);
  }
}

// ហៅ database ដោយប្រើសិទ្ធិអ្នកប្រើ (auth) ឬសិទ្ធិ function (គ្មាន auth)
async function db(path, body, auth) {
  const url = env("SUPABASE_URL"), k = auth ? key1("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY") : key1("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");
  const h = { apikey: k, "Content-Type": "application/json" };
  if (auth) h.Authorization = auth;
  else if (k.startsWith("eyJ")) h.Authorization = "Bearer " + k;
  const r = await fetch(`${url}/rest/v1/${path}`, { method: body ? "POST" : "GET", headers: h, body: body ? JSON.stringify(body) : undefined });
  const t = await r.text(), j = t ? JSON.parse(t) : null;
  if (!r.ok) throw new Stop(r.status === 401 ? "login" : "db", j?.message ?? r.status);
  return j;
}
const settle = (x, status, d = {}) =>
  db("rpc/payway_settle", {
    p_tran: x.tran_id,
    p_status: status,
    p_original: d.original_amount ?? null,
    p_paid: d.payment_amount ?? null,
    p_currency: String(d.payment_currency ?? "").toUpperCase(),
    p_apv: String(d.apv ?? ""),
    p_test: conf().test,
  });

async function ask(c, tran) {
  const t = reqTime();
  return await payway(c, "check-transaction-2", { req_time: t, merchant_id: c.id, tran_id: tran, hash: await sign(t + c.id + tran, c.key) });
}
// សួរ ABA ផ្ទាល់ជានិច្ច។ មិនជឿសារដែលផ្ញើចូលមកទេ
async function check(c, x) {
  if (!["new", "pending"].includes(x.status)) return x.status;
  const r = await ask(c, x.tran_id), code = String(r?.status?.code ?? ""), d = r?.data ?? {}, old = Date.now() - Date.parse(x.created_at) > (LIFE + 10) * 60000;
  if (code !== "00" && code !== "0") {
    if (code === "6" && !DOMAIN.test(r?.status?.message ?? "")) return old ? await settle(x, "expired") : x.status; // ABA មិនទាន់មានប្រតិបត្តិការនេះ
    throw new Stop("aba_check_" + code, r?.status?.message ?? "");
  }
  const st = String(d.payment_status ?? "").toUpperCase(), n = Number(d.payment_status_code);
  if (n === 0 && st === "APPROVED") return await settle(x, "approved", d);
  if (n === 7) return await settle(x, "closed");
  if (n === 3) return await settle(x, "failed");
  return old ? await settle(x, "expired") : "pending";
}
async function close(c, x) {
  const s = await check(c, x);
  if (!["new", "pending"].includes(s)) return s;
  const t = reqTime();
  const r = await payway(c, "close-transaction", { req_time: t, merchant_id: c.id, tran_id: x.tran_id, hash: await sign(t + c.id + x.tran_id, c.key) });
  const code = String(r?.status?.code ?? "");
  // 5 = ABA មិនស្គាល់ប្រតិបត្តិការនេះ ដូច្នេះគ្មានអ្វីត្រូវបិទ
  if (code === "00" || code === "0" || code === "5") return await settle(x, "closed");
  return await check(c, x);
}
const COL = "tran_id,invoice_id,job_id,amount,original,currency,status,created_at";

// ---------- សងប្រាក់វិញ ----------
// key អាចបិទភ្ជាប់ជាបន្ទាត់តែមួយ ឬគ្មានបន្ទាត់ BEGIN/END ក៏បាន
function rsaKey(text) {
  const kind = /BEGIN RSA PUBLIC KEY/.test(text) ? "RSA PUBLIC KEY" : "PUBLIC KEY";
  const b = text.replace(/\\n/g, "").replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const pem = (k) => `-----BEGIN ${k}-----\n${b.match(/.{1,64}/g)?.join("\n") ?? ""}\n-----END ${k}-----\n`;
  for (const k of [kind, "RSA PUBLIC KEY"]) {
    try {
      const o = createPublicKey(pem(k));
      if (o.asymmetricKeyType === "rsa") return o;
    } catch { /* សាកទម្រង់បន្ទាប់ */ }
  }
  throw new Stop("rsa");
}
// ABA កំណត់៖ បំបែកជាដុំ 117 bytes, RSA PKCS#1 v1.5, ភ្ជាប់គ្នា រួច base64
function seal(c, o) {
  const k = rsaKey(c.rsa), d = Buffer.from(JSON.stringify(o)), out = [];
  for (let i = 0; i < d.length; i += 117) out.push(publicEncrypt({ key: k, padding: constants.RSA_PKCS1_PADDING }, d.subarray(i, i + 117)));
  return Buffer.concat(out).toString("base64");
}
const endRefund = (id, status) => db("rpc/payway_refund_end", { p_id: id, p_status: status });
// មើលពី ABA ថាចំនួនសងសរុបឡើងឬនៅ
async function resolve(c, f) {
  if (!["new", "unknown"].includes(f.status)) return f.status;
  if (f.status === "new" && Date.now() - Date.parse(f.created_at) < 60000) return "unknown"; // ការសងដើមអាចកំពុងដំណើរការ
  const r = await ask(c, f.tran_id), code = String(r?.status?.code ?? "");
  if (code !== "00" && code !== "0") throw new Stop("refund_old");
  const got = Number(r?.data?.refund_amount ?? NaN), was = Number(f.before), want = was + Number(f.original);
  if (got >= want - 0.001) return await endRefund(f.id, "done");
  if (Math.abs(got - was) < 0.001) return await endRefund(f.id, "failed");
  return await endRefund(f.id, "unknown");
}
async function refund(c, b, auth) {
  if (!c.rsa) throw new Stop("norsa");
  rsaKey(c.rsa);
  const f = await db("rpc/payway_refund_new", { p_tran: String(b.tran_id ?? ""), p_job: b.job_id ?? null, p_amount: b.amount ?? null, p_note: b.note ?? "", p_test: c.test }, auth);
  let r;
  try {
    const t = reqTime(), sealed = seal(c, { mc_id: c.id, tran_id: b.tran_id, refund_amount: Number(f.original) });
    r = await post(`${c.base}/api/merchant-portal/merchant-access/online-transaction/refund`, { request_time: t, merchant_id: c.id, merchant_auth: sealed, hash: await sign(t + c.id + sealed, c.key) });
  } catch (e) {
    await endRefund(f.id, "unknown"); // មិនដឹងថា ABA បានសងឬនៅ ដូច្នេះមិនសងម្តងទៀតដោយស្វ័យប្រវត្តិទេ
    return reply({ status: "unknown", id: f.id, detail: e?.code ?? "" });
  }
  const code = String(r?.status?.code ?? "");
  if (code === "00" || code === "0") return reply({ status: await endRefund(f.id, "done"), id: f.id });
  if (/^PTL\d+$/.test(code)) {
    await endRefund(f.id, "failed");
    throw new Stop("rf_" + code, r?.status?.message ?? "");
  }
  await endRefund(f.id, "unknown");
  return reply({ status: "unknown", id: f.id, detail: code });
}

async function callback(req) {
  const c = conf(), raw = (await req.text()).slice(0, 5000);
  let b = {};
  try {
    b = JSON.parse(raw);
  } catch {
    b = Object.fromEntries(new URLSearchParams(raw));
  }
  // merchant_ref_no = លេខរបស់យើង។ tran_id អាចជាលេខរបស់ ABA
  for (const id of [b.merchant_ref_no, b.tran_id]) {
    if (!/^P[0-9A-F]{19}$/.test(String(id ?? ""))) continue;
    const [x] = await db(`payway_tx?select=${COL}&tran_id=eq.${id}`);
    if (x) {
      await check(c, x);
      break;
    }
  }
  return reply({ ok: true });
}

async function makeQr(c, n) {
  // បិទ QR ចាស់របស់វិក្កយបត្រនេះ កុំឱ្យអតិថិជនបង់ពីរដង
  const [me] = await db(`payway_tx?select=${COL}&tran_id=eq.${n.tran_id}`);
  const olds = await db(`payway_tx?select=${COL}&invoice_id=eq.${me.invoice_id}&status=in.(new,pending)&tran_id=neq.${n.tran_id}&order=created_at.desc&limit=5`);
  for (const x of olds) {
    const s = await close(c, x).catch(() => "");
    if (s === "paid" || s === "over") {
      await settle(me, "closed");
      return reply({ status: s, tran_id: x.tran_id });
    }
  }
  const t = reqTime(), amount = Number(n.original), cur = n.currency, opt = "abapay_khqr", type = "purchase", tpl = "template3_color";
  const cb = b64(`${env("SUPABASE_URL")}/functions/v1/payway?cb=1`);
  // លំដាប់ត្រូវតាមឯកសារ ABA៖ ... items, ឈ្មោះ, អ៊ីមែល, ទូរស័ព្ទ ទុកទទេ (មិនផ្ញើទិន្នន័យអតិថិជន)
  const hash = await sign(t + c.id + n.tran_id + amount + type + opt + cb + cur + LIFE + tpl, c.key);
  let r;
  try {
    r = await payway(c, "generate-qr", { req_time: t, merchant_id: c.id, tran_id: n.tran_id, amount, currency: cur, purchase_type: type, payment_option: opt, callback_url: cb, lifetime: LIFE, qr_image_template: tpl, hash });
  } catch (e) {
    await settle(me, "pending"); // មិនដឹងថា ABA បានទទួលឬនៅ ដូច្នេះនៅតែពិនិត្យបន្ត
    throw e;
  }
  const code = String(r?.status?.code ?? "");
  if (!["0", "00"].includes(code) || !/^data:image\/(png|jpeg);base64,/.test(r.qrImage ?? "")) {
    await settle(me, "failed");
    throw new Stop("aba_" + code, r?.status?.message ?? "");
  }
  await settle(me, "pending");
  return reply({ status: "pending", tran_id: n.tran_id, amount: Number(n.amount), original: amount, currency: cur, qr: r.qrImage, test: c.test });
}

async function handle(req) {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return reply({ error: "method" }, 405);
  const u = new URL(req.url);
  if (u.searchParams.get("cb") === "1") return await callback(req);
  const auth = req.headers.get("authorization") ?? "", c = conf();
  const b = await req.json().catch(() => ({}));
  // អតិថិជនបង់តាមតំណតាមដាន៖ មិនបាច់ចូលគណនី ប៉ុន្តែត្រូវមាន token របស់វិក្កយបត្រ
  if (b.op === "link_qr" || b.op === "link_check") {
    const tok = String(b.token ?? "");
    if (!/^[0-9a-f]{32}$/.test(tok)) throw new Stop("input");
    if (!c.id || !c.key) throw new Stop("setup");
    if (b.op === "link_qr") return await makeQr(c, await db("rpc/payway_link", { p_token: tok, p_currency: b.currency ?? "USD", p_test: c.test }));
    if (!/^P[0-9A-F]{19}$/.test(String(b.tran_id ?? ""))) throw new Stop("input");
    const [x] = await db("rpc/payway_link_tx", { p_token: tok, p_tran: b.tran_id });
    if (!x) throw new Stop("input");
    return reply({ status: await check(c, x) });
  }
  if (!auth) throw new Stop("login");
  if (b.op === "ping") {
    if ((await db("rpc/payway_owner", {}, auth)) !== true) throw new Stop("owner");
    if (!c.id || !c.key) return reply({ ok: false, test: c.test, missing: [!c.id && "PAYWAY_MERCHANT_ID", !c.key && "PAYWAY_API_KEY"].filter(Boolean) });
    const r = await ask(c, "PING" + reqTime()), code = String(r?.status?.code ?? "");
    // 6 = រកលេខសាកមិនឃើញ មានន័យថា ABA ទទួលស្គាល់ Merchant ID និង key
    const ok = ["6", "00", "0"].includes(code) && !DOMAIN.test(r?.status?.message ?? "");
    let refunds = false;
    try {
      refunds = !!c.rsa && !!rsaKey(c.rsa);
    } catch { /* key មិនត្រឹមត្រូវ */ }
    return reply({ ok, test: c.test, refunds, rsa: !!c.rsa, code, message: String(r?.status?.message ?? "").slice(0, 200) });
  }
  if (!c.id || !c.key) throw new Stop("setup");
  if (b.op === "qr") {
    const n = await db("rpc/payway_new", { p_invoice: b.invoice_id ?? null, p_job: b.job_id ?? null, p_amount: b.amount ?? null, p_test: c.test, p_currency: b.currency ?? "USD" }, auth);
    return await makeQr(c, n);
  }
  if (b.op === "check" || b.op === "close") {
    if (!/^P[0-9A-F]{19}$/.test(String(b.tran_id ?? ""))) throw new Stop("input");
    const [x] = await db(`payway_tx?select=${COL}&tran_id=eq.${b.tran_id}`, null, auth); // RLS៖ ត្រូវតែជាបុគ្គលិក
    if (!x) throw new Stop("input");
    return reply({ status: b.op === "check" ? await check(c, x) : await close(c, x) });
  }
  if (b.op === "refund") return await refund(c, b, auth);
  if (b.op === "refund_check") {
    if ((await db("rpc/payway_owner", {}, auth)) !== true) throw new Stop("owner");
    if (!/^[0-9a-f-]{36}$/.test(String(b.id ?? ""))) throw new Stop("input");
    const [f] = await db(`payway_refunds?select=*&id=eq.${b.id}`, null, auth);
    if (!f) throw new Stop("input");
    return reply({ status: await resolve(c, f) });
  }
  throw new Stop("input");
}
Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch (e) {
    if (!(e instanceof Stop)) console.error("payway", e?.message);
    return reply({ error: e instanceof Stop ? e.code : "server", detail: e?.detail ?? "" });
  }
});
