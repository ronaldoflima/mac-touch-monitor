# Mac Touch Monitor contributor instructions

## Language

Use English for everything written for this project. This applies to human and automated contributions, regardless of the language used in the conversation.

- Write commit subjects and bodies, branch names, tag annotations, repository descriptions, issue titles and descriptions, pull request titles and descriptions, review comments, release notes, and changelogs in English.
- Use English for identifiers, tests, fixtures, diagnostics, error messages, UI labels, accessibility text, permission prompts, documentation, and examples.
- Translate incoming requirements before adding them to the repository. Preserve exact protocol values, hardware identifiers, and third-party names required for interoperability.

## Changes and validation

- Keep the app in userspace. Use public macOS APIs and scope exclusive HID access to the selected USB touchscreen.
- Keep existing preference keys and stored values compatible across updates. Provide a migration if a stored value must change.
- Keep changes focused. Avoid unrelated formatting, generated artifacts, and unnecessary logging.
- Build with `make app` for app changes. For parser, mapping, or gesture changes, update the relevant checks in `Tests/main.swift` and run `make test`.
- Distinguish hardware observations from synthetic tests. Report the device and checks used, and identify anything that still needs physical verification.
- Do not replace a running installation or change privacy permissions as part of a build.

## Before committing or publishing

- Review `git diff --cached` and run `git diff --cached --check`.
- Check author and committer addresses. Use a public-safe address such as the GitHub noreply address.
- Keep credentials, personal or internal identifiers, machine-specific paths, session references, raw captures, and diagnostic logs out of commits, issues, and pull requests.
- Confirm the target repository and branch. Do not rewrite shared history or change repository visibility without explicit authorization.
