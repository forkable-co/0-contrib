# Licensing & provenance standard

The 0 suite is FOSS with no lock-in; licensing is part of that promise.

1. **Licence.** Apps and shared libraries are **MPL-2.0** unless a repo's `## This repository` states
   otherwise, with `LICENSE` present. A new source file carries no conflicting header.
2. **Third-party code.** Only dependencies under permissive or weak-copyleft licences compatible with
   MPL-2.0 (MIT, Apache-2.0, BSD, MPL, ISC). **No GPL/AGPL** in a library or app we distribute. When in
   doubt, ask before adding the dependency.
3. **Attribution.** Vendored or adapted third-party code keeps its licence and notice, recorded in `NOTICE`
   (or `ATTRIBUTION.md`). Don't strip copyright headers.
4. **Originality.** The suite's apps are **original** work for the NGO sector. Do not copy proprietary code,
   trademarks, brand assets, icons or copyrighted text into a repo. Interoperating with a format or API is
   fine; reproducing someone's protected material is not.
5. **No lock-in, enforced.** Every app exports its data in an open, documented format and is self-hostable
   with documented steps (core rule 5). A feature that would trap data in a hosted-only service is rejected.
6. **Secrets are not content.** Credentials, tokens and customer data never enter a repo, a fixture, or a
   log (see `security.md`).
