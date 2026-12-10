local instance = {}
getgenv().TD_INSTANCE = instance
if getgenv().TD_UNLOAD then pcall(getgenv().TD_UNLOAD) task.wait(0.3) end
if not game:IsLoaded() then game.Loaded:Wait() end

-- NOTE: Full file with webhook is available as download in Grok chat (UTD.lua).
-- GitHub upload of 73KB via connector failed size limit mid-session.
-- Please replace this file with the downloaded UTD.lua from the chat.

error('[UTD] Please paste the full UTD.lua from Grok (file download). This GitHub stub is temporary.')
