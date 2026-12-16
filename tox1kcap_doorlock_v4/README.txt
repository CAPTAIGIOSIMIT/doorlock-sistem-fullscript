TOX1KCAP DOOR ADMIN V4.0
ESX LEGACY - BLACK / RED NUI

FEATURES
- Modern black/red NUI administration panel.
- /dooradmin command with ESX admin-group and optional ACE permission checks.
- Add doors in-game by aiming at the door object and pressing E.
- Live locked/unlocked state with red 🔒 and green 🔓 icons.
- In-world interaction prompt; authorized players press E to lock/unlock.
- Search doors and filter by locked/unlocked status.
- Edit door name, job access rules, minimum job grade and interaction distance.
- Admins can force lock/unlock directly from the panel.
- Delete doors with an in-game confirmation dialog.
- Server-side permission, job/grade, distance and cooldown checks.
- Automatic persistence in doors.json; no SQL required.
- Automatic import attempt from the previous tox1kcap_doorlock_v2 / tox1kcap_doorlock doors.json.

INSTALLATION
1. Extract the folder "tox1kcap_doorlock_v4" into your server resources folder.
2. Make sure ESX Legacy is started first.
3. Add this to server.cfg:

   ensure es_extended
   ensure tox1kcap_doorlock_v4

4. Stop the old doorlock resources so two systems do not control the same doors:

   stop tox1kcap_doorlock_v2
   stop tox1kcap_doorlock

   Do not delete the old folders until V4 has had a chance to import the old doors.json.
5. Restart the server, or run:

   refresh
   ensure tox1kcap_doorlock_v4

OPEN THE ADMIN PANEL
- In game, use: /dooradmin
- By default, ESX groups "admin" and "superadmin" can use it.
- Optional ACE permission (also add this to server.cfg if you want to use ACE):

   add_ace group.admin tox1kcap.dooradmin allow

ADD A DOOR
1. Open /dooradmin.
2. Press "ΠΡΟΣΘΗΚΗ ΠΟΡΤΑΣ".
3. Aim directly at the door object and press E.
4. Enter a name, optional job access and interaction distance.
5. Press SAVE. The door is created locked and saved in doors.json.

JOB ACCESS FORMAT
- police:0
- ambulance:2
- police:0, ambulance:2, mechanic:0
- The number is the minimum ESX job grade.
- Leave the access field empty to use Config.PublicWhenNoJobs.

PLAYER USE
- Walk within the configured interaction distance.
- The prompt displays 🔒 when locked and 🔓 when unlocked.
- Press E to toggle the door. The server validates job, grade and distance.

ADMIN PANEL
- The lock/unlock action on a door row changes the door immediately (admin only).
- The edit action changes name, job access and interaction distance.
- The delete action asks for confirmation before removing the door.
- Changes are saved automatically; do not edit doors.json while the resource is running.

CONFIGURATION (config.lua)
- Config.AdminGroups: ESX groups allowed to manage doors.
- Config.AdminAce: optional ACE permission string.
- Config.AdminCommand: command used to open the panel.
- Config.InteractKey: default E (38).
- Config.DefaultDoorDistance: default interaction distance.
- Config.MinDoorDistance / Config.MaxDoorDistance: allowed distance range.
- Config.PublicWhenNoJobs: true means an empty job list is public.
- Config.AdminBypassDoorAccess: lets admins use doors regardless of job rules.
- Config.MaxDoors: maximum number of saved doors.

MIGRATION FROM V2
- Keep the old resource folder in resources while starting V4 for the first time.
- V4 tries to read doors.json from tox1kcap_doorlock_v2 or tox1kcap_doorlock and writes imported entries into its own doors.json.
- If automatic import is not possible, copy the old doors.json into the V4 folder while V4 is stopped, then start V4.
- After confirming the doors exist in /dooradmin, the old folder can be removed.

IMPORTANT NOTES
- Requires ESX Legacy (es_extended).
- No ox_lib, oxmysql or SQL dependency is required.
- Add each leaf of a double door as a separate entry if the map uses two separate door objects.
- Door selection must hit an actual map object. Some custom map doors may be part of a larger mesh and cannot be selected as an independent object.
- Test the system in your server after installation; door models and custom map assets can differ between servers.
