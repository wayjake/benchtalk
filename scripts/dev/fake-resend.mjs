// A stand-in for Resend, for trying email on a local dev server without the
// real service. Loaded before the server, it answers every call to
// api.resend.com itself, so nothing leaves the machine:
//
//   NODE_OPTIONS="--import ./scripts/dev/fake-resend.mjs" FAKE_RESEND=accept \
//   RESEND_API_KEY=placeholder-not-a-key EMAIL_FROM="BenchTalk Test <test@localhost>" \
//   npm run dev -- --port 5174 --strictPort
//
// FAKE_RESEND=accept answers as a sent email; anything else (the default)
// refuses with a 422, to try the "didn't send" paths. Each call is logged with
// [fake-resend]. Never set a real RESEND_API_KEY alongside it: the stand-in
// is what keeps the key from being used, and a typo in NODE_OPTIONS would not.
const accept = process.env.FAKE_RESEND === "accept";
const real = globalThis.fetch;
globalThis.fetch = async (input, init) => {
  const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
  if (url.startsWith("https://api.resend.com")) {
    console.log(`[fake-resend] ${accept ? "accepted (not sent)" : "refused"}`, init?.method ?? "GET", url);
    return accept
      ? new Response(JSON.stringify({ id: `stand-in-${Date.now()}` }), { status: 200, headers: { "content-type": "application/json" } })
      : new Response(JSON.stringify({ message: "Test server: email is switched off" }), { status: 422, headers: { "content-type": "application/json" } });
  }
  return real(input, init);
};
console.log(`[fake-resend] answering Resend calls here (${accept ? "accept" : "refuse"})`);
