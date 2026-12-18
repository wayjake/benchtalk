# Legal pages

Published 2026-12-18 as web pages, which are now the only copy (the drafts that
were here went into them): `/privacy`, `/terms`, `/support` and `/child-safety`,
in `app/routes/privacy.tsx`, `terms.tsx`, `support.tsx` and `child-safety.tsx`,
on `app/components/LegalPage.tsx`. Company name, address, email, governing law
and the "Last updated" date are in `app/utils/legal.ts`. `/api/v1/config` links
the apps to them.

When a feature changes what's collected or who it's shared with (a new
provider, analytics, location), update `/privacy` in the same pull request, and
the date in `utils/legal.ts`. When `/terms` changes in substance, bump
`TERMS_VERSION` in `app/utils/moderation.ts` so the apps ask everyone to agree
again. Not legal advice: the open questions for a lawyer are in
`docs/store-requirements.md`.
