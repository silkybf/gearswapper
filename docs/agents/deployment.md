# Local WoW Deployment

Part of [AGENTS.md](../../AGENTS.md), section 8.

The desktop development repository and installed addon
directory are separate locations.

The intended workflow is:

    Desktop development repository
                  |
                  v
         Local deployment script
                  |
                  v
    WoW/_forever_/Interface/AddOns/GearSwapper
                  |
                  v
            In-game testing

### Source of Truth

- Treat the desktop repository as the development source.
- Treat the installed addon directory as a deployment target.
- Never use the installed addon copy as the primary source.
- Never automatically copy installed addon files back into
  the repository.
- Investigate unexpected changes in the installed addon
  directory before overwriting them.

### Deployment Requirements

- Preserve the existing local deployment mechanism.
- Inspect existing deployment scripts before changing them.
- Deploy from the active working directory.
- Include relevant uncommitted changes.
- Support local testing without Git commits.
- Support local testing without GitHub pushes.
- Support local testing without pull requests.
- Never automatically switch to main during deployment.
- Never automatically pull remote changes during deployment.
- Never automatically publish or release during deployment.
- Respect the existing authorized local deployment workflow.

### Deployment Contents

Deploy only files required for addon operation.

These may include:

- GearSwapper.toc
- GearSwapper.lua
- Additional runtime Lua modules
- Required XML files
- Runtime textures and assets
- Required bundled libraries

Inspect the addon manifest and runtime dependencies when
determining which files to deploy.

### Deployment Exclusions

Exclude development-only files and directories:

- .git/
- .github/
- .gitignore
- AGENTS.md
- README.md
- tests/
- Development scripts
- Build caches
- Editor configuration
- Temporary files
- Virtual environments
- Personal configuration
- Credentials and secrets

### Deployment Safety

- Validate source and destination paths before copying.
- Confirm the destination is the intended GearSwapper directory.
- Prevent accidental nested addon directories.
- Never modify unrelated addons.
- Never delete or replace the entire AddOns directory.
- Never modify the WoW WTF directory.
- Never overwrite or delete player SavedVariables.
- Avoid destructive directory synchronization.
- Verify required runtime files after deployment.
- Report deployment failures accurately.

A successful deployment confirms file delivery only.
In-game functionality requires separate verification.
