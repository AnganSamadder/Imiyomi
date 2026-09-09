# Repository and app identity

`wanikani-mobile` is the GitHub repository name. It does not rename the app.

After a future repository rename, update local Git remote URLs and repository links in contributor documentation, provenance records, and open operational plans. Check any external CI or integration settings that reference the repository. The repository workflow uses no hard-coded owner/repository path.

The existing app identity is configured in `apps/ios/project.yml` and its app plist. A repository rename does not require changing the displayed app name, bundle identifier, URL schemes, authentication configuration, keychain identifiers, or persisted-data keys. Changes to those identifiers need a separate compatibility and migration decision.
