# Release checklist

For a preview built by tag CI, set `TAG` to the version under test and run `gh attestation verify TinyWhis-macOS.zip --repo amirparsadd/TinyWhis --source-ref "refs/tags/$TAG"`. Repeat for Windows and Linux and compare SHA256SUMS.

For archives published from a successful main build by `preview.yml`, use `--signer-workflow amirparsadd/TinyWhis/.github/workflows/preview.yml` in place of `--source-ref`. Check the original build and commit linked in the release notes against the tag. If an archive was built locally, disclose the build source and any missing attestations in the release notes. Only tag CI builds qualify for stable promotion.

For Developer ID releases, restrict the apple-release environment to protected version tags and require maintainer review. Set the environment secrets DEVELOPER_ID_P12 (base64), P12_PASSWORD, DEVELOPER_ID (certificate identity), NOTARY_KEY (p8 contents), NOTARY_KEY_ID and NOTARY_ISSUER. Enable the repository variable NOTARIZE only after provisioning. Update the preview signing disclosure for that tag.

## Manual acceptance

Record OS, app version, language, results and any dropped clauses in the release log. Use a disposable document with English and Persian text in each row.

| Surface | Required checks |
| --- | --- |
| TextEdit, Notepad, GTK editor | Insert, change the caret mid-recording, change the selection, switch apps, cancel a live draft, retry after a delayed insert |
| Safari, Chrome, Firefox | Edit a textarea and a contenteditable field. Verify password fields are rejected |
| VS Code and another Electron editor | Verify clipboard restoration, no-clipboard recovery, and that Undo removes the expected edit |
| Terminal and integrated terminal | Dictate a newline command and a literal phrase. No commands should execute |
| Microphone | Test a physical device, unplug, pause, resume, sleep, and verify automatic insertion at the five-minute limit |
| Accessibility | Traverse each Mac page at minimum and enlarged sizes with VoiceOver, in both languages and both appearances. Confirm input level, active section and row action names |
| Distribution | Download the quarantined ZIP on a clean Mac, validate notarization, then upgrade from the prior version. Install Windows and Linux packages with their setup scripts and test the global shortcut |

Require successful CI, verified provenance, notarization and the complete matrix before running **Promote verified preview** on main. Protect the stable environment with a required reviewer. The workflow reuses the original archive bytes.
