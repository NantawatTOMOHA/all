# Stay With Me - Custom Lines (Optional)

This optional mod lets you replace the companion's speech lines with your own text.
It ships no lines of its own: the file is yours, and it lives outside the Workshop
folder so updates and resubscribes cannot delete it.

## Install

1. Enable **Stay With Me - Custom Lines (Optional)** in the mod list.
2. Create `C:\Users\<you>\Zomboid\mod_storage\StayWithMeLines\IG_UI.json`.
3. Restart the game or reload the save after editing the file.

## Format

- UTF-8, no BOM.
- Flat JSON: one `"Key": "Value",` per line.
- `{` and `}` on their own lines.
- No nested objects and no arrays.

## Keys

Use the same keys as the base mod:

- `IGUI_NotAlone_Say_<Suffix>` for the companion's normal lines.
- `IGUI_NotAlone_SayM_<Suffix>` for the male companion variant.

The full key list is in
`Contents/mods/Bridge/common/media/lua/shared/Translate/EN/IG_UI.json`.
Copy the keys that start with `IGUI_NotAlone_Say`.

## Example

```json
{
    "IGUI_NotAlone_Say_MeetJoin": "I'll come with you.",
    "IGUI_NotAlone_Say_JobLootFull": "My pack is full, %1."
}
```

## Values

- `%1`, `%2` are replaced with the line's arguments.
- `\n` inserts a newline.
- `\"` inserts a quote.
- Empty values are ignored; the bundled line is used instead.

## Multiplayer

Singleplayer works. In multiplayer the file is per client: each player needs
their own `Zomboid/Lua/StayWithMeLines/IG_UI.json`. The host's file does not
reach other players.

## Troubleshooting

- Enable debug logging and look for `[BridgeSpeech] user override keys=N loaded=yes`
  or `[BridgeSpeech] user override none`.
- Confirm the path is exactly `Zomboid/Lua/StayWithMeLines/IG_UI.json`.
- A malformed line is skipped; the remaining keys still load.
- A UTF-8 BOM can break parsing. Save the file as UTF-8 without BOM.
- The file is read at game start; restart or reload the save after editing.
