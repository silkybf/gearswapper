# Version Management

Part of [AGENTS.md](../../AGENTS.md), section 19.

Use semantic versioning.

### Patch Releases

Examples: 1.4.1, 1.4.2

Suitable for:

- Bug fixes
- Reliability improvements
- Compatibility corrections
- Testing improvements
- Minor maintenance

### Minor Releases

Examples: 1.5.0, 1.6.0

Suitable for:

- New user-facing functionality
- Settings interface improvements
- New configuration options
- Significant backward-compatible enhancements

### Major Releases

Examples: 2.0.0

Suitable for:

- Breaking changes
- Major architectural changes
- Incompatible configuration changes

### Version Updates

When preparing an approved version change:

- Update GearSwapper.toc.
- Update README.md.
- Update CHANGELOG.md if present.
- Keep version references consistent.
- Preserve the correct game interface version.
- Verify documentation reflects implemented functionality.

Do not automatically increment the version for every commit.

Never create release tags or publish releases without
Jared's explicit approval.
