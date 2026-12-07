# Legal pages: drafts

Drafts of the pages both app stores require, written from what the code
actually collects and sends (checked 2026-12-07). **Not published and not legal
advice.** Have them reviewed, fill in every `[bracketed]` item, then publish
them as `/privacy`, `/terms`, `/support` and `/child-safety`, which
`/api/v1/config` already links to.

When a feature changes what's collected or who it's shared with (a new
provider, analytics, location), update `privacy.md` in the same pull request.
When `terms.md` changes in substance, bump `TERMS_VERSION` in
`app/utils/moderation.ts` so the apps ask everyone to agree again.
