# Repository and app identity

`wanikani-mobile` is the new private publication repository. The previous repository is [wanikani-mobile-archive](https://github.com/AnganSamadder/wanikani-mobile-archive). The new repository starts from exact accepted main `6a2e56dcc4c94c00d5f72a30f67c141490bfe8cf` and selected active branches. Old PRs, their reviews and archival refs remain in the archive; accepted work is not replayed.

Repository and PR number together identify a review. Historical PR links use the archive name explicitly. New contribution entries name the current repository and its actual assigned PR number. [Cutover mappings](provenance/repository-cutover.json) record continued active work when its new PR is assigned. Repository-name reuse must not redirect an old PR reference to an unrelated new PR.

The app name, bundle identifier, URL schemes, authentication configuration, Keychain identifiers and persisted-data keys remain unchanged. Repository workflows use checkout and local paths without a hard-coded owner/repository. Local remotes, protection rules, permissions and integrations are configured separately by the repository owner.
