# Modern MFD and MFK entry

Enable **Modern MFDs and MFK Installed** in the mission aircraft properties.
The pilot and copilot have independent pages but share one MFK scratchpad.
It stays hidden while empty, including its background. Typing,
pasting or arming DEL shows it at the bottom centre of both powered, unfolded
screens on FLT, HVR, HSD and their menus. **TGP never displays the scratchpad or
its entry hints**; switching to TGP retains the buffer for use on FLT/HSD.
Successful transfer or CLR hides it again. Actual validation errors and NAV/system
notices remain separate from the scratchpad, so important messages can still
appear when no text is being entered.
During normal entry, only the buffer/cursor or **DEL** mode indicator is shown;
there are no on-screen usage/tutorial prompts. Controls are described below.

## Type first, then select the field

1. Type on the MFK before selecting a field. The scratchpad keeps the text when
   changing pages; either head can use it.
2. Open the destination page and press the bezel key beside the editable field.
3. A compatible entry transfers to that field and empties the scratchpad.
   An invalid entry leaves both the field and scratchpad text unchanged and
   shows a format/range message.

For example, open **HSD → NAV SETUP → NEW WPT**, type a name, then press **L1
NAME**. Type latitude, longitude and elevation separately and transfer each with
**L2**, **L3** and **L4**. These transfers update the **draft only**. Press **R5
STORE** to save the waypoint; neither typing nor field transfer changes active
navigation. Transfer or clear remaining scratchpad text before STORE.

Waypoint names accept up to 16 letters, digits, spaces or hyphens. LAT/LON accept
signed decimal degrees or hemisphere-labelled coordinates, such as `N 13 30.000`
and `E 144 45.000`. Elevation is signed feet MSL. The form's **R4** changes the
coordinate format; UTM/MGRS entries transfer through the single **L2 GRID** field.
MGRS retains the entered cell precision and uses its centre, not implied metre
accuracy. The scratchpad holds up to 256 characters and scrolls long entries.

On **FLT → MENU → FUEL**, select **RSV LB** or **RSV MIN** after typing the
reserve. On **FLT → MENU → LSR**, select **CODE** after typing a valid four-digit
laser code. The native laser must be available; check the subsequent setting
status. These are settings, not fuel controls or commands to fire the laser.

## MFK functions

| Key | Action |
| --- | --- |
| **CLR** | Empty the scratchpad and cancel pending DEL. |
| **DEL** | Empty the pad and arm a one-shot **DELETE NEXT FIELD** mode. Press DEL again or CLR to cancel. |
| **← / →** | Move the insertion cursor in the scratchpad. |
| **ENT** (internal RTN) | Reserved; does **not** submit typed text or store a waypoint. |

DEL clears the next waypoint draft field. Clearing a grid clears **both**
coordinates. Clearing a reserve sets it to zero in the selected units. Mandatory
laser codes cannot be cleared. A non-field action cancels DEL; it does not turn
ordinary browsing into record deletion. Whole-waypoint deletion still uses its
explicit **DELETE → CONFIRM** workflow; plan-leg removal retains its explicit
draft action and separate activation/discard handling.

If both heads become unavailable (off or folded), or bus power is lost, pending
entry is discarded. Queue loss/overflow also clears the pad and reports a fault:
use CLR or retype before trying again. One remaining powered, unfolded head
keeps the shared entry available.

## Optional Ctrl+V

Clipboard entry is **disabled by default**. With the module's clipboard Special
Option enabled, hover the MFK **ENT** key and use **Ctrl+V**. The existing native
bridge pastes plain text into the scratchpad; it never presses a field key or
stores a waypoint. Select the destination field separately. Pasting inserts at
the cursor; use CLR first to replace the complete entry. Unsupported or oversized
pastes are rejected without partially inserting text. Requests captured before
an intervening edit or loss of availability are not replayed into a new entry.

## Facility filter and search

Open **HSD → NAV SETUP → FACILITIES**. **R1 FILTER** cycles directly through
**ALL → AIRPORT → HELIPORT → VOR → DME → TACAN → NDB → ALL**, without opening
another page. The browser shows the current type and matching count.

Type a name or identifier in the scratchpad and press **L5 SEARCH**. It applies a
case-insensitive literal substring search to facility names/identifiers and clears
the scratchpad. The active query appears beneath the type/count header. Type and
search filters combine; changing type keeps the query. **SEARCH with an empty
scratchpad clears the search only**, leaving the selected type unchanged.
Whitespace is trimmed/collapsed; multiline queries are rejected without changing
the active search or losing scratchpad text. Each head has its own type/query.
No matches can mean the terrain has no matching facilities, not necessarily no
terrain data. R6 leaves the browser; type/query persist when reopened.

Filtering/browsing does not store points, activate a plan, tune radios or change
guidance. Use the existing explicit **STORE WPT**, **DIRECT** or plan-insertion
actions when wanted. Classification depends on the terrain catalogue metadata.

## Validation boundary

The automated tests exercise actual Lua workflows, keypad/clipboard transport
with mocked cockpit parameters, both head compositions and footer geometry.
Native click delivery, text/stencil rendering, clipboard focus, VR legibility and
two-crew use still require a matched-candidate DCS test. No new native host
compatibility is claimed.
