-- The Quest Pod joins The Pod, the addon with the windows, the widgets and the options menu (The Pod's Core/Addons.lua).
local ADDON, QCG = ...
if not ThePod then return end -- only right after an update, until the game is restarted (Core.lua says so)
QCG.UI = ThePod
QCG.Pod = ThePod.RegisterAddon(ADDON, {}, { order = 20 })
