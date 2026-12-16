Config = {}

-- ESX groups allowed to open /dooradmin and manage doors.
Config.AdminGroups = { 'admin', 'superadmin' }
-- Optional ACE permission. Add: add_ace group.admin tox1kcap.dooradmin allow
Config.AdminAce = 'tox1kcap.dooradmin'
Config.AdminCommand = 'dooradmin'

-- Door interaction and selection.
Config.InteractKey = 38 -- E
Config.InteractDistance = 2.0
Config.DefaultDoorDistance = 2.0
Config.MinDoorDistance = 1.0
Config.MaxDoorDistance = 5.0
Config.SelectionDistance = 8.0
Config.ServerInteractDistance = 6.0 -- hard server-side maximum, with a small network grace beyond door distance

-- Access rules.
-- An empty job list means public access when this is true.
Config.PublicWhenNoJobs = true
-- Admins may lock/unlock doors from the admin panel even without the door's job access.
Config.AdminBypassDoorAccess = true

-- Safety / performance.
Config.MaxDoors = 1000
Config.ToggleCooldownMs = 700
Config.AdminActionCooldownMs = 350
Config.PromptEnabled = true

-- If the v2/v1 resource is present and V4 doors.json is empty, import its doors once.
Config.LegacyResourceNames = { 'tox1kcap_doorlock_v2', 'tox1kcap_doorlock' }

-- Enable only for troubleshooting.
Config.Debug = false
