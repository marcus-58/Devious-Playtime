Scriptname DPTConfigLoader extends Quest

String Property StrategiesFile = "DeviousPlaytime/strategies" AutoReadOnly
String Property ActionsFile = "DeviousPlaytime/actions" AutoReadOnly
String Property AnimationsFile = "DeviousPlaytime/animations" AutoReadOnly
String Property SpeechEventsFile = "DeviousPlaytime/speech_events" AutoReadOnly
String Property DialogueFile = "DeviousPlaytime/dialogue_en" Auto

; Per-file cached load state (corrupt JSON never causes reload thrashing)
Bool _stratTried = False
Bool _stratGood = False
Bool _actTried = False
Bool _actGood = False
Bool _animTried = False
Bool _animGood = False
Bool _legacyAnimWarned = False
Bool _speechTried = False
Bool _speechGood = False
Bool _dlgTried = False
Bool _dlgGood = False

Function ReloadAll()
	_stratTried = False
	_stratGood = False
	_actTried = False
	_actGood = False
	_animTried = False
	_animGood = False
	_speechTried = False
	_speechGood = False
	_dlgTried = False
	_dlgGood = False

	JsonUtil.Unload(StrategiesFile, False)
	JsonUtil.Unload(ActionsFile, False)
	JsonUtil.Unload(AnimationsFile, False)
	JsonUtil.Unload(SpeechEventsFile, False)
	JsonUtil.Unload(DialogueFile, False)

	EnsureStrategiesLoaded()
	EnsureActionsLoaded()
	EnsureAnimationsLoaded()
	EnsureSpeechEventsLoaded()
	EnsureDialogueLoaded()
EndFunction

Function EnsureLoaded()
	EnsureStrategiesLoaded()
	EnsureActionsLoaded()
	EnsureAnimationsLoaded()
	EnsureSpeechEventsLoaded()
	EnsureDialogueLoaded()
EndFunction

Bool Function EnsureStrategiesLoaded()
	If !_stratTried
		_stratTried = True
		JsonUtil.Load(StrategiesFile)
		_stratGood = JsonUtil.IsGood(StrategiesFile)
		If !_stratGood
			Debug.Trace("[DeviousPlaytime] Warning: Failed to load " + StrategiesFile + " -> " + JsonUtil.GetErrors(StrategiesFile))
		EndIf
	EndIf
	Return _stratGood
EndFunction

Bool Function EnsureActionsLoaded()
	If !_actTried
		_actTried = True
		JsonUtil.Load(ActionsFile)
		_actGood = JsonUtil.IsGood(ActionsFile)
		If !_actGood
			Debug.Trace("[DeviousPlaytime] Warning: Failed to load " + ActionsFile + " -> " + JsonUtil.GetErrors(ActionsFile))
		EndIf
	EndIf
	Return _actGood
EndFunction

Bool Function EnsureAnimationsLoaded()
	If !_animTried
		_animTried = True
		JsonUtil.Load(AnimationsFile)
		_animGood = JsonUtil.IsGood(AnimationsFile)
		If !_animGood
			Debug.Trace("[DeviousPlaytime] Warning: Failed to load " + AnimationsFile + " -> " + JsonUtil.GetErrors(AnimationsFile))
		ElseIf !_legacyAnimWarned && !JsonUtil.HasStringValue(AnimationsFile, "anim.verbal_tease.ff_mode")
			_legacyAnimWarned = True
			Debug.Trace("[DeviousPlaytime] Legacy animations.json: keeping custom queries. Missing actions use light reactions, absent alternatives are skipped.", 1)
		EndIf
	EndIf
	Return _animGood
EndFunction

Bool Function EnsureSpeechEventsLoaded()
	If !_speechTried
		_speechTried = True
		JsonUtil.Load(SpeechEventsFile)
		_speechGood = JsonUtil.IsGood(SpeechEventsFile)
		If !_speechGood
			Debug.Trace("[DeviousPlaytime] Warning: Failed to load " + SpeechEventsFile + " -> " + JsonUtil.GetErrors(SpeechEventsFile))
		EndIf
	EndIf
	Return _speechGood
EndFunction

Int Function GetSpeechEventId(String asEventKey)
	If EnsureSpeechEventsLoaded() && JsonUtil.HasIntValue(SpeechEventsFile, "event." + asEventKey)
		Return JsonUtil.GetIntValue(SpeechEventsFile, "event." + asEventKey, 0)
	EndIf
	Return 0
EndFunction

Int Function GetSpeechVariantCount(String asEventKey)
	If EnsureSpeechEventsLoaded() && JsonUtil.HasIntValue(SpeechEventsFile, "count." + asEventKey)
		Return JsonUtil.GetIntValue(SpeechEventsFile, "count." + asEventKey, 1)
	EndIf
	Return 1
EndFunction

Bool Function EnsureDialogueLoaded()
	If !_dlgTried
		_dlgTried = True
		JsonUtil.Load(DialogueFile)
		_dlgGood = JsonUtil.IsGood(DialogueFile)
		If !_dlgGood
			Debug.Trace("[DeviousPlaytime] Warning: Failed to load " + DialogueFile + " -> " + JsonUtil.GetErrors(DialogueFile))
		EndIf
	EndIf
	Return _dlgGood
EndFunction

Float Function GetStrategyFloat(String asKey, Float afDefault = 1.0)
	If EnsureStrategiesLoaded() && JsonUtil.HasFloatValue(StrategiesFile, asKey)
		Return JsonUtil.GetFloatValue(StrategiesFile, asKey, afDefault)
	EndIf
	Return afDefault
EndFunction

Int Function GetActionInt(String asKey, Int aiDefault = -1)
	If EnsureActionsLoaded() && JsonUtil.HasIntValue(ActionsFile, asKey)
		Return JsonUtil.GetIntValue(ActionsFile, asKey, aiDefault)
	EndIf
	Return aiDefault
EndFunction

Float Function GetActionFloat(String asKey, Float afDefault = 0.0)
	If EnsureActionsLoaded() && JsonUtil.HasFloatValue(ActionsFile, asKey)
		Return JsonUtil.GetFloatValue(ActionsFile, asKey, afDefault)
	EndIf
	Return afDefault
EndFunction

String Function GetAnimString(String asKey, String asDefault = "")
	If EnsureAnimationsLoaded() && JsonUtil.HasStringValue(AnimationsFile, asKey)
		Return JsonUtil.GetStringValue(AnimationsFile, asKey, asDefault)
	EndIf
	Return asDefault
EndFunction

Int Function GetAnimInt(String asKey, Int aiDefault = 1)
	If EnsureAnimationsLoaded() && JsonUtil.HasIntValue(AnimationsFile, asKey)
		Return JsonUtil.GetIntValue(AnimationsFile, asKey, aiDefault)
	EndIf
	Return aiDefault
EndFunction

String Function PickRawLine(String asKey, String asFallback = "")
	If EnsureDialogueLoaded()
		Int cnt = JsonUtil.StringListCount(DialogueFile, asKey)
		If cnt > 0
			Int idx = Utility.RandomInt(0, cnt - 1)
			String picked = JsonUtil.StringListGet(DialogueFile, asKey, idx)
			If picked != ""
				Return picked
			EndIf
		EndIf
	EndIf
	Return asFallback
EndFunction

String Function GetLineByIndex(String asKey, Int aiIndex = 0, String asFallback = "")
	If EnsureDialogueLoaded()
		Int cnt = JsonUtil.StringListCount(DialogueFile, asKey)
		If cnt > 0
			If aiIndex < 0 || aiIndex >= cnt
				aiIndex = 0
			EndIf
			String picked = JsonUtil.StringListGet(DialogueFile, asKey, aiIndex)
			If picked != ""
				Return picked
			EndIf
		EndIf
	EndIf
	Return asFallback
EndFunction

String Function ReplaceAll(String asSource, String asToken, String asReplacement)
	If asSource == "" || asToken == ""
		Return asSource
	EndIf
	Int tokenLen = StringUtil.GetLength(asToken)
	Int pos = StringUtil.Find(asSource, asToken)
	Int guard = 0
	While pos >= 0 && guard < 16
		String prefix = ""
		If pos > 0
			prefix = StringUtil.Substring(asSource, 0, pos)
		EndIf
		String suffix = StringUtil.Substring(asSource, pos + tokenLen)
		asSource = prefix + asReplacement + suffix
		pos = StringUtil.Find(asSource, asToken)
		guard += 1
	EndWhile
	Return asSource
EndFunction

String Function FormatText(String asRaw, Actor akDom, String asTitle, String asSafeword)
	If asRaw == ""
		Return ""
	EndIf
	String domName = "Your partner"
	String subj = "she"
	String poss = "her"
	If akDom != None
		domName = akDom.GetDisplayName()
		If domName == ""
			domName = akDom.GetActorBase().GetName()
		EndIf
		If akDom.GetActorBase().GetSex() == 0
			subj = "he"
			poss = "his"
		EndIf
	EndIf
	String effTitle = asTitle
	If effTitle == ""
		If akDom != None && akDom.GetActorBase().GetSex() == 0
			effTitle = "Master"
		Else
			effTitle = "Mistress"
		EndIf
	EndIf
	String effSafe = asSafeword
	If effSafe == ""
		effSafe = "Red"
	EndIf
	String res = ReplaceAll(asRaw, "{dom}", domName)
	res = ReplaceAll(res, "{title}", effTitle)
	res = ReplaceAll(res, "{subj}", subj)
	res = ReplaceAll(res, "{poss}", poss)
	res = ReplaceAll(res, "{safeword}", effSafe)
	Return res
EndFunction

String Function GetDomLine(String asEventKey, Int aiTone, Actor akDom, String asTitle, String asSafeword, String asFallback = "")
	String prefix = "playful."
	If aiTone == 1
		prefix = "strict."
	EndIf
	String raw = PickRawLine(prefix + asEventKey, asFallback)
	Return FormatText(raw, akDom, asTitle, asSafeword)
EndFunction

String Function GetNarrLine(String asEventKey, Actor akDom, String asTitle, String asSafeword, String asFallback = "")
	String raw = PickRawLine("narr." + asEventKey, asFallback)
	Return FormatText(raw, akDom, asTitle, asSafeword)
EndFunction

String Function GetPCLine(String asSubKey, Actor akDom, String asTitle, String asSafeword, String asFallback = "")
	String raw = PickRawLine("pc." + asSubKey, asFallback)
	Return FormatText(raw, akDom, asTitle, asSafeword)
EndFunction

String Function GetSysLine(String asSysKey, String asFallback = "")
	Return PickRawLine("sys." + asSysKey, asFallback)
EndFunction

Float Function GetIniFloat(String asSection, String asKey, Float afDefault)
    If DPTNative.IsNativeLoaded()
        Return DPTNative.GetIniFloat(asSection, asKey, afDefault)
    EndIf
    Return afDefault
EndFunction

Int Function GetIniInt(String asSection, String asKey, Int aiDefault)
    If DPTNative.IsNativeLoaded()
        Return DPTNative.GetIniInt(asSection, asKey, aiDefault)
    EndIf
    Return aiDefault
EndFunction

Float Function RandomIniFloat(String asSection, String asMinKey, Float afMinDefault, String asMaxKey, Float afMaxDefault)
    Float low = GetIniFloat(asSection, asMinKey, afMinDefault)
    Float high = GetIniFloat(asSection, asMaxKey, afMaxDefault)
    If high < low
        high = low
    EndIf
    Return Utility.RandomFloat(low, high)
EndFunction

Bool Function GetIniBool(String asSection, String asKey, Bool abDefault)
    If DPTNative.IsNativeLoaded()
        Return DPTNative.GetIniBool(asSection, asKey, abDefault)
    EndIf
    Return abDefault
EndFunction
