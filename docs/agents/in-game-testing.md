# In-Game Testing

Part of [AGENTS.md](../../AGENTS.md), section 17.

When the game client is available, verify relevant scenarios:

- Addon loading without Lua errors
- Settings panel registration
- Equipment Manager integration
- Actual equipment swapping
- Exact equipment restoration
- Combat restrictions
- Flight path behaviour
- Death and resurrection
- Dungeon and raid transitions
- Talent group changes
- Rapid state changes
- Missing equipment recovery
- Full bag recovery
- UI reloads
- Logout and reconnect behaviour
- SavedVariables persistence
- Settings interface appearance and controls
- Compatibility with other installed addons
- Unexpected chat output or repeated errors

Record:

- Addon version
- Game client version
- Tested scenarios
- Expected behaviour
- Observed behaviour
- Errors and reproduction steps
- Remaining limitations

### Development Without Game Access

When the game client is unavailable:

- Continue feature implementation and bug fixes.
- Complete automated regression testing.
- Expand simulated API coverage where useful.
- Complete independent code reviews.
- Update documentation.
- Record outstanding in-game verification requirements.
- Never describe simulated behaviour as confirmed in-game.
- Avoid blocking unrelated development unnecessarily.
