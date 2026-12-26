# User Interface

Part of [AGENTS.md](../../AGENTS.md), section 13.

When implementing the settings interface:

- Follow the native WoW interface style.
- Use controls supported by the target game client.
- Integrate with the existing addon settings panel.
- Keep the interface simple and intuitive.
- Avoid unnecessary configuration complexity.
- Support equipment set names containing spaces.
- Refresh available equipment choices when appropriate.
- Handle renamed and deleted equipment sets gracefully.
- Preserve existing slash command functionality.
- Share validation and settings logic between GUI controls
  and slash commands.
- Keep displayed settings synchronized with SavedVariables.
- Avoid requiring UI reloads unless technically necessary.
- Provide helpful descriptions for configurable settings.
- Avoid unnecessary chat output.

Potential settings include:

- Enable or disable GearSwapper
- Riding equipment set selection
- Talent group equipment assignments
- Dungeon swapping preferences
- Pending restoration status
- Retry and recovery controls

Implement features within the approved task scope.

Visual appearance and game-client behaviour require separate
in-game verification.
