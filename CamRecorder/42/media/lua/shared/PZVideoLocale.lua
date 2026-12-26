-- UI JSON escapes percent signs for B42 Java formatting; format typed Lua arguments exactly once.
CAMRECORDER_ACCENT_PROBE = "Videoc\195\161mara digital"
function CamRecorderText(key, ...)
    local text = getText("UI_CamRecorder_" .. key)
    if select("#", ...) == 0 then return text end
    local ok, formatted = pcall(string.format, text, ...)
    return ok and formatted or text
end
