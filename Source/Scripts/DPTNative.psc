Scriptname DPTNative Hidden

; Returns True if DeviousPlaytime.dll is loaded and the DD NG device database has been indexed
Bool Function IsAvailable() global native

; Reloads device_exclusions.json & device_preferences.json and rescans all installed DD plugins
Int Function ReloadAndRescan() global native

; Total number of accepted DD devices across all installed plugins
Int Function GetTotalScannedCount() global native

; Number of scanned DD devices matching the given preset ID
Int Function GetPresetMatchCount(String asPresetId) global native

; Dynamic list of preset IDs and display labels from device_preferences.json
String[] Function GetPresetIds() global native
String[] Function GetPresetLabels() global native

; Picks a random preset marked auto_theme=true (used when Preset=none and AutoThemeWhenNone=True)
String Function PickRandomAutoThemePreset() global native

; Picks a compliant, non-overlapping scanned DD inventory Armor for akSlotKw matching asPresetId
Armor Function PickScannedDevice(Actor akTarget, Keyword akSlotKw, String asPresetId, String asExtraTag = "", Bool abAllowChastity = True, Bool abAllowHeavy = True, Bool abAllowSensory = True, Bool abRequireEscapable = False) global native

; Checks whether an inventory DD Armor (e.g. from follower bag) matches asPresetId
Bool Function DoesDeviceMatchPreset(Armor akInvDevice, String asPresetId) global native

; Checks whether an inventory DD Armor is excluded by device_exclusions.json
Bool Function IsDeviceExcluded(Armor akInvDevice) global native

; Native registrations do not exist if the DLL did not load.
Bool Function IsNativeLoaded() Global
    Return SKSE.GetPluginVersion("DeviousPlaytime") > 0
EndFunction

Bool Function IsScannerReady() Global
    If !IsNativeLoaded()
        Return False
    EndIf
    Return IsAvailable()
EndFunction

Function TraceInteraction(Int aiAttempt, String asMessage) global native
Bool Function ReloadIni() global native
String Function GetIniStatus() global native
Float Function GetIniFloat(String asSection, String asKey, Float afDefault) global native
Int Function GetIniInt(String asSection, String asKey, Int aiDefault) global native
Bool Function GetIniBool(String asSection, String asKey, Bool abDefault) global native
