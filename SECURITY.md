# Security

Report vulnerabilities privately through GitHub Security Advisories. Omit account identifiers, signing material, access tokens and purchase tokens from issues and logs.

Pull requests build without app secrets or signing keys. The release workflow packages explicit files from its own run. Only the tag publication job can write release assets. It checks the main commit, tag shape, package version and SHA-256 without checking out or running repository scripts. Review any changes to workflows, build scripts and dependency locks before merging.

Keep entitlements server-side on Android. Never unlock a purchase from a client event alone. Use a test account and a sandbox product for integration tests.
