# Release Workflow

Part of [AGENTS.md](../../AGENTS.md), section 22.

The standard development and release process is:

1. Synchronize the development environment safely.
2. Implement changes on develop.
3. Run automated regression tests.
4. Complete independent code review.
5. Resolve confirmed findings.
6. Update documentation and version information.
7. Deploy locally when requested.
8. Perform relevant in-game validation when available.
9. Push approved changes to develop.
10. Verify GitHub Actions results.
11. Review the develop-to-main pull request.
12. Confirm required checks and conversations are resolved.
13. Obtain Jared's explicit merge approval.
14. Squash merge into main.
15. Verify the resulting main branch.
16. Reconcile develop with the released main history using
    an approved, non-destructive approach.
17. Create a version tag or release only when authorized.

Development pushes and draft pull requests may occur before
in-game validation to preserve work and support collaboration.

Never automatically delete develop following a release.
