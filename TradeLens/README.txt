TradeLens 1.02.001
World of Warcraft: Wrath of the Lich King 3.3.5a (Interface 30300)
Author / Maintainer: Sinus_Iridum

OVERVIEW
TradeLens enhances Blizzard's original player trade window with a companion panel docked to its right. It summarizes both sides' six trade slots and gold, monitors observed offer changes, displays prominent warnings, and records a concise chronological history for the current trade.

INSTALLATION
1. Exit WoW or fully close the client.
2. Extract the TradeLens folder into Interface\AddOns\
3. Start the game and enable TradeLens in the AddOns list. The in-game master switch defaults to enabled.
4. Replace the entire old TradeLens folder when upgrading so the matching Lua files and .toc are installed together.

CONFIGURATION GUI
- Open the settings window with /tradelens config (also /tlens config).
- You can also click Settings on the TradeLens panel while a trade is open.
- The slash command and Settings button use the same open routine. If the GUI cannot initialize, TradeLens prints a diagnostic instead of silently doing nothing.
- Changes are saved automatically to the global SavedVariables file TradeLensDB.
- Settings and profiles are shared across all characters on the account; they are not per-character.

GLOBAL PROFILES
- Default is the main profile and is always present.
- Use the native dropdown beside Active profile to switch profiles.
- Enter a name and use New to create a fresh profile with default settings.
- Use Copy to duplicate the active profile, Rename to rename a custom profile, or Delete to remove a custom profile.
- Default cannot be renamed or deleted. Deleting a custom profile asks for confirmation where the client provides StaticPopup_Show.
- Reset settings resets the active profile's settings to defaults.
- Existing flat settings from TradeLens 1.00.000 are migrated into the Default profile on first load.

NUMERIC INPUT FIELDS
- Scale, horizontal/vertical offsets, and History batches use the ButtonForge-style inset edit-box treatment with a gold focus border. Horizontal and vertical offsets support negative values when the panel is moved left of or above Blizzard's trade window.

AVAILABLE SETTINGS
- Informational or Review Confirmation mode. Informational warnings auto-clear after five seconds while history remains; Review Confirmation warnings stay until acknowledged, and a new detected change resets the acknowledgment.
- Change-alert sound.
- Show/hide the in-panel change history.
- Compact slot rows or expanded slot rows. Both modes always show all six positions on each side; compact mode changes row spacing and the empty-slot label only.
- High-contrast warning styling.
- Ignore your own item/gold changes while continuing to detect the other player’s changes.
- Separate change panels beneath your offer and the other player’s offer, so each warning is tied to the side that changed.
- Drag the TradeLens panel by its title/header. Position is saved to the active global profile and reused across reloads, characters, and future trades.
- Lock panel position to prevent accidental dragging; Reset layout restores the default placement and unlocks movement.
- Panel scale, horizontal offset, and vertical offset relative to Blizzard's trade window. Numeric offsets remain available and support negative values when the panel is moved to the left or above the trade window.
- Number of change batches retained in the current trade's history.

SLASH COMMANDS
/tradelens config    Open the configuration GUI
/tradelens ledger    Open the persistent Trade Ledger
/tradelens enable    Enable TradeLens monitoring
/tradelens disable   Disable TradeLens monitoring without disabling the addon in the AddOns menu
/tradelens mode      Toggle Informational / Review Confirmation mode
/tradelens info      Select Informational mode
/tradelens review    Select Review Confirmation mode
/tradelens sound     Toggle the change-alert sound
/tradelens history   Toggle the in-panel change history
/tradelens status    Print the active profile and current settings

CHANGE DETECTION
TradeLens compares normalized snapshots and waits for repeated matching observations before committing a change. This helps ignore transient/incomplete API values and repeated event notifications. Multiple changes observed together are grouped into one history batch, with individual before-and-after details retained in that batch. A later change creates a new batch.

IMPORTANT LIMITATIONS
- TradeLens does not replace Blizzard's trade system or its Accept/Cancel controls.
- Review Confirmation is an acknowledgment workflow, not a hard lock. The WoW 3.3.5a protected UI can still allow a player to use Blizzard's original Accept control without acknowledging TradeLens.
- The addon can only report details exposed by the client API. It cannot guarantee that every possible trade manipulation is detected or that a trade is safe.
- Quick change history is session-only and is cleared when the trade closes; persistent completed transactions are stored separately in the Trade Ledger.
- Item details and events can vary on private-server clients. TradeLens polls while a trade is open to reduce reliance on a single event source.

MASTER ENABLE / DISABLE
- Use the TradeLens enabled checkbox near the top of the configuration GUI, or /tradelens enable and /tradelens disable.
- Disabling hides the TradeLens trade panel and stops TradeLens monitoring. It does not disable Blizzard's trade window, delete saved data, or remove the configuration/ledger commands.
- The master switch is global and independent of the selected profile.

TRADE LEDGER
- Open the persistent completed-trade database with /tradelens ledger or the Open Trade Ledger button in configuration.
- The Trade Ledger is separate from the temporary quick change history shown during an active trade.
- Records contain timestamp, partner, character, profile, item names/links and stack quantities where exposed, and gold given/received.
- The ledger is global across characters. It retains up to 1,000 records and drops the oldest record when the cap is exceeded. Use Delete Entry... in the detail pane to remove only the selected transaction, or Clear All... to erase the whole ledger; both destructive actions require confirmation.
- Partner and Item search boxes use the same plain EditBox + explicit backdrop pattern as ButtonForge's Subprofile name field, avoiding the clipped InputBoxTemplate rendering seen on translucent WotLK frames.
- Profile filtering is OFF by default; therefore, all records are shown regardless of profile. Enable Filter by profile to narrow to a specific profile. Character filtering defaults to All characters. Profile, character, partner, and item filters combine.
- Each record retains the active profile and character at completion; the profile active when the trade opened is also stored for reference. Later profile switches or renames do not rewrite historical records.
- A record is committed only when TradeLens observed both players' accept states and no later offer mutation/cancel before TRADE_CLOSED. Wrath 3.3.5a private servers can vary in event behavior, so validate successful and canceled trades in your own client. This event heuristic cannot provide an absolute server-side guarantee.
- The ledger only stores transactions completed while TradeLens is enabled and monitoring the trade.

IMPORTANT LIMITATIONS
- TradeLens cannot block Blizzard's protected Accept button or guarantee detection of every possible trade manipulation.
- The addon records what the 3.3.5a client exposes. Missing item details or unusual private-server trade events may limit a record's completeness or completion detection.
