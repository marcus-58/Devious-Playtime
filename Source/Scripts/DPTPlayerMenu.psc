Scriptname DPTPlayerMenu extends Quest

Actor Property PlayerRef Auto

; Remaining cooldown seconds (never stores GetCurrentRealTime across restarts)
Float _activeCooldownRem = 0.0

DPTController Function Ctrl()
	Return (Self as Quest) as DPTController
EndFunction

Float Function GetCooldownRemaining()
	Return _activeCooldownRem
EndFunction

Function TickCooldown(Float afDt)
	If _activeCooldownRem > 0.0
		_activeCooldownRem -= afDt
		If _activeCooldownRem < 0.0
			_activeCooldownRem = 0.0
		EndIf
	EndIf
EndFunction

Function ResetEphemeralCooldowns()
	_activeCooldownRem = 0.0
EndFunction

Function RefreshHotkeys()
	UnregisterForAllKeys()
	DPTController c = Ctrl()
	If c.OOCKey > 0
		RegisterForKey(c.OOCKey)
	EndIf
	If c.ActionMenuKey > 0 && c.ActionMenuKey != c.OOCKey
		RegisterForKey(c.ActionMenuKey)
	EndIf
EndFunction

Event OnKeyDown(Int aiKeyCode)
	If Utility.IsInMenuMode() || UI.IsMenuOpen("Console") || UI.IsMenuOpen("Dialogue Menu")
		Return
	EndIf
	DPTController c = Ctrl()
	If aiKeyCode == c.OOCKey
		c.ShowOOCEmergencyMenu()
	ElseIf aiKeyCode == c.ActionMenuKey
		OpenActiveSubMenu(False)
	EndIf
EndEvent

Bool Function HasUIExtensions()
	Return Game.GetModByName("UIExtensions.esp") != 255
EndFunction

; --- Crisp 8-Wedge Radial Wheel (UIWheelMenu) + Vanilla Message Fallback (NO UIListMenu!) ---
; Fixes #26: UIWheelMenu.OpenMenu() returns 0..7 on pick, -1 on cancel, and 255 on lock/open timeout!
Int Function ShowWheelOrFallback(String[] asLabels, String[] asTooltips, Int[] aiColors, Message akFallbackMsg, Int aiCancelIndex = -1)
	Bool wheelTimedOut = False
	If HasUIExtensions()
		UIMenuBase wheel = UIExtensions.GetMenu("UIWheelMenu", True)
		If wheel != None
			wheel.ResetMenu()
			Int i = 0
			While i < 8
				If i < asLabels.Length && asLabels[i] != ""
					wheel.SetPropertyIndexString("optionLabelText", i, asLabels[i])
					If i < asTooltips.Length && asTooltips[i] != ""
						wheel.SetPropertyIndexString("optionText", i, asTooltips[i])
					Else
						wheel.SetPropertyIndexString("optionText", i, asLabels[i])
					EndIf
					wheel.SetPropertyIndexBool("optionEnabled", i, True)
					If i < aiColors.Length && aiColors[i] > 0
						wheel.SetPropertyIndexInt("optionTextColor", i, aiColors[i])
					EndIf
				Else
					wheel.SetPropertyIndexBool("optionEnabled", i, False)
				EndIf
				i += 1
			EndWhile
			Int pick = wheel.OpenMenu()
			If pick == -1
				Return -1
			EndIf
			If pick >= 0 && pick <= 7
				If aiCancelIndex >= 0 && pick == aiCancelIndex
					Return -1
				EndIf
				Return pick
			EndIf
			; pick == 255 (or out-of-range): UIWheelMenu failed to open / timed out -> fall back safely!
			wheelTimedOut = True
		EndIf
	EndIf
	If wheelTimedOut
		Int waitTries = 0
		While UI.IsMenuOpen("CustomMenu") && waitTries < 6
			Utility.Wait(0.05)
			waitTries += 1
		EndWhile
		If UI.IsMenuOpen("CustomMenu")
			Debug.Notification("Devious Playtime: Radial menu was busy; try again in a moment.")
			Return -1
		EndIf
	EndIf
	If akFallbackMsg != None
		Int btn = akFallbackMsg.Show()
		If aiCancelIndex >= 0 && btn == aiCancelIndex
			Return -1
		EndIf
		Return btn
	EndIf
	Return -1
EndFunction

; --- Player Active Sub Wheel (Hotkey Insert -> UIWheelMenu 1-2 word wedges + full tooltips) ---
Function OpenActiveSubMenu(Bool abFromDialogue = False)
	DPTController c = Ctrl()
	If abFromDialogue
		Utility.Wait(0.15)
	EndIf
	If c.ContractDomRef == None
		Debug.Notification("Devious Playtime: Speak to a follower first to set up an arrangement.")
		Return
	EndIf
	If !c.HasAnyActivePlay()
		Debug.Notification("Devious Playtime: No active playtime session. Speak to your Dom about your arrangement to begin.")
		Return
	EndIf

	Bool gagged = c.IsPlayerGagged()
	String domName = c.GetDomName()

	String[] labels = new String[8]
	String[] tips = new String[8]
	Int[] colors = new Int[8]

	If gagged
		labels[0] = "Whimper"
		tips[0] = "Whimper behind your gag and plead with " + domName + " for mercy"
		labels[1] = "Plead"
		tips[1] = "Lock pleading eyes on " + domName + " to beg for permission to cum"
		labels[2] = "Glare"
		tips[2] = "Lift your chin behind your gag and glare defiantly at " + domName
	Else
		labels[0] = "Beg"
		tips[0] = "Beg " + domName + " for mercy or a lighter touch"
		labels[1] = "Release?"
		tips[1] = "Ask " + domName + " for permission to cum"
		labels[2] = "Brat"
		tips[2] = "Talk back and provoke " + domName
	EndIf

	labels[3] = "Serve"
	tips[3] = "Offer to serve " + domName + " and earn favor"
	labels[4] = "Challenge"
	tips[4] = "Propose a kinky minigame wager to " + domName
	labels[5] = "Status"
	tips[5] = "Check current mode, Dom mood, release status, and applied gear"
	labels[6] = "Safeword"
	tips[6] = "Use safeword (" + c.Safeword + ") - stop playtime immediately"
	labels[7] = "Cancel"
	tips[7] = "Close menu"

	colors[6] = 0xFF6666
	colors[7] = 0x999999

	Int pick = ShowWheelOrFallback(labels, tips, colors, c.FallbackSubMenuMsg, 7)
	If pick < 0
		Return
	EndIf
	ExecuteActiveAction(pick, gagged)
EndFunction

; --- Shared Entry Point for Both Radial Wheel & Native Dialogue Active Actions ---
Function RunDialogueActiveAction(Int aiPick)
	DPTController c = Ctrl()
	If c.ContractDomRef == None
		Debug.Notification("Devious Playtime: Speak to a follower first to set up an arrangement.")
		Return
	EndIf
	If !c.HasAnyActivePlay() && aiPick != 5
		Debug.Notification("Devious Playtime: No active playtime session. Speak to your Dom about your arrangement to begin.")
		Return
	EndIf
	ExecuteActiveAction(aiPick, c.IsPlayerGagged())
EndFunction

Function ExecuteActiveAction(Int aiPick, Bool abGagged)
	DPTController c = Ctrl()

	; Status (5) and Safeword (6) ALWAYS bypass cooldown
	If aiPick == 5
		ShowStatusSummary()
		Return
	ElseIf aiPick == 6
		c.TriggerSafeword()
		Return
	EndIf

	; Challenge (4) checks cooldown & launches unified rule-briefing dialogue (cooldown consumed on actual start!)
	If aiPick == 4
		c.FlushElapsedTime()
		If _activeCooldownRem > 0.0
			Int remC = (_activeCooldownRem as Int) + 1
			Debug.Notification("Devious Playtime: Catch your breath (" + remC + "s).")
			c.NotifyStatusTimerActive()
			Return
		EndIf
		OpenMinigameProposalMenu()
		Return
	EndIf

	; Fixes #19: Check AskPermission eligibility BEFORE consuming cooldown!
	If aiPick == 1
		If c.GetMinigameMgr().IsActive() || c.IsPunishmentActive() || c.GetDirector().IsAnyRitualOrContinuePending()
			Debug.Notification("Finish your current challenge first.")
			Return
		EndIf
		If c.HasOrgasmPermission
			Debug.Notification("You already have orgasm permission.")
			Return
		EndIf
	EndIf

	; Settle elapsed real time before checking active cooldown (works even in Idle)
	c.FlushElapsedTime()
	If _activeCooldownRem > 0.0
		Int rem = (_activeCooldownRem as Int) + 1
		Debug.Notification("Devious Playtime: Catch your breath (" + rem + "s).")
		c.NotifyStatusTimerActive()
		Return
	EndIf
	_activeCooldownRem = c.ActionCooldownSec as Float
	c.NotifyStatusTimerActive()

	If aiPick == 0
		HandleBeg(abGagged)
	ElseIf aiPick == 1
		HandleAskPermission(abGagged)
	ElseIf aiPick == 2
		HandleBrat(abGagged)
	ElseIf aiPick == 3
		HandleServe()
	EndIf
EndFunction

Function ShowStatusSummary()
	DPTController c = Ctrl()
	String modeStr = "Idle"
	If c.SessionMode == 1
		modeStr = "Travel Loop"
	ElseIf c.SessionMode == 2
		modeStr = "Dedicated"
	EndIf
	String moodStr = "Neutral"
	If c.DomMood == 0
		moodStr = "Pleased"
	ElseIf c.DomMood == 2
		moodStr = "Pressuring"
	EndIf
	String permStr = "Denied"
	If c.HasOrgasmPermission
		permStr = "Permitted"
	EndIf
	Debug.Notification("[" + modeStr + "] Dom: " + c.ContractDomRef.GetDisplayName() + " (" + moodStr + ") | Release: " + permStr + " | Applied: " + c.GetDeviceMgr().GetAppliedCount())
EndFunction

Function HandleBeg(Bool abGagged)
	DPTController c = Ctrl()
	Int myEpoch = c.SessionEpoch
	Debug.Notification("You plead with " + c.GetDomName() + ".")
	Utility.Wait(0.5)
	If c.SessionEpoch != myEpoch || c.ContractDomRef == None
		Return
	EndIf
	If c.DomMood == 0 || Utility.RandomInt(0, 1) == 0
		c.AdjustMood(-1)
		c.GetAnimAdapter().DomSpeak("player_beg_accept", "")
		c.GetExecutor().ExecuteDDAction("deflate", True, True)
	Else
		c.GetAnimAdapter().DomSpeak("player_beg_tease", "")
		c.GetExecutor().ExecuteDDAction("vibrate_low", True, True)
	EndIf
EndFunction

Function HandleAskPermission(Bool abGagged)
	DPTController c = Ctrl()
	If c.GetMinigameMgr().IsActive() || c.IsPunishmentActive()
		Debug.Notification("Finish your current challenge first.")
		Return
	EndIf
	If c.HasOrgasmPermission
		Debug.Notification("You already have orgasm permission.")
		Return
	EndIf
	Int myEpoch = c.SessionEpoch
	Debug.Notification("You ask " + c.GetDomName() + " for permission to cum.")
	Utility.Wait(0.5)
	If c.SessionEpoch != myEpoch || c.ContractDomRef == None || c.GetMinigameMgr().IsActive() || c.IsPunishmentActive()
		Return
	EndIf
	Float meter = BSSNative.GetOrgasmMeter()
	Bool grant = (c.DomMood == 0 && meter >= 60.0) || (c.DomMood == 1 && meter >= 80.0 && c.Strategy != 2 && Utility.RandomInt(0, 1) == 0)
	If grant
		c.GetDirector().GrantOrgasmPermission(True)
	Else
		c.GetAnimAdapter().DomSpeak("player_perm_deny", "")
	EndIf
EndFunction

Function HandleBrat(Bool abGagged)
	DPTController c = Ctrl()
	Int myEpoch = c.SessionEpoch
	Debug.Notification("You talk back to " + c.GetDomName() + ".")
	Utility.Wait(0.5)
	If c.SessionEpoch != myEpoch || c.ContractDomRef == None
		Return
	EndIf
	c.AdjustMood(1)
	c.GetAnimAdapter().DomSpeak("player_brat", "")
	If c.RuleManagementMode == 1 && c.Strategy == 0 && c.DomMood == 2
		c.Strategy = Utility.RandomInt(1, 2)
		c.SyncGlobals()
	EndIf
	c.GetExecutor().ExecuteDirectAction("spank", True, True)
EndFunction

Function HandleServe()
	DPTController c = Ctrl()
	Int myEpoch = c.SessionEpoch
	Debug.Notification("You offer to serve " + c.GetDomName() + ".")
	c.GetAnimAdapter().PlayServeScene()
	If c.SessionEpoch != myEpoch || c.ContractDomRef == None
		Return
	EndIf
	c.AdjustMood(-1)
	c.GetAnimAdapter().DomSpeak("player_serve_done", "")
EndFunction

; --- Challenge Sub-Wheel (when triggered via Hotkey Wheel; Dialogue uses native Minigame topics!) ---
Bool Function OpenMinigameProposalMenu()
	DPTController c = Ctrl()
	If c.GetMinigameMgr().IsActive() || c.IsPunishmentActive()
		Debug.Notification("Devious Playtime: A challenge is already running.")
		Return False
	EndIf

	String[] labels = new String[8]
	String[] tips = new String[8]
	Int[] colors = new Int[8]

	labels[0] = "Escape"
	tips[0] = "Escape Wager: Unlock newly locked restraints while vibrating before cumming"
	labels[1] = "Endurance"
	tips[1] = "Adventure Endurance: Survive " + c.TravelEnduranceTarget + " surprise surges while traveling"
	labels[2] = "Edge Surf"
	tips[2] = "Edge Surfing: Stay between 65% and 95% for " + c.EdgeSurfDuration + "s without cumming"
	labels[3] = "Red/Green"
	tips[3] = "Red Light / Green Light: Obey Dom's resist and release commands"
	labels[4] = "Public"
	tips[4] = "Public Show: Flirt with " + c.PublicShowTargetCount + " townsfolk while soulgems surge"
	labels[5] = "Cancel"
	tips[5] = "Close menu"
	colors[5] = 0x999999

	Int pick = ShowWheelOrFallback(labels, tips, colors, c.FallbackMinigameMsg, 5)
	If pick >= 0 && pick <= 4
		Return c.GetDirector().LaunchWheelMinigameBriefing(pick)
	EndIf
	Return False
EndFunction

; --- Fixes #19: Shared Player Minigame Proposal Entry (Native Dialogue & Wheel enforce identical cooldown!) ---
Bool Function CanStartProposedMinigame(Bool abEnforceCooldown, Bool abOwnBriefing)
	DPTController c = Ctrl()
	If c.GetDirector().RejectMinigameForPendingTamper()
		Debug.Notification("Devious Playtime: Resolve the pending device check first.")
		Return False
	EndIf
	If c.ContractDomRef == None || c.GetMinigameMgr().IsActive() || c.IsPunishmentActive() || (!abOwnBriefing && c.GetDirector().IsAnyRitualOrContinuePending())
		Debug.Notification("Devious Playtime: Another activity is pending or your Dom is unavailable.")
		Return False
	EndIf
	If abEnforceCooldown
		c.FlushElapsedTime()
		If _activeCooldownRem > 0.0
			Int rem = (_activeCooldownRem as Int) + 1
			Debug.Notification("Devious Playtime: Catch your breath (" + rem + "s).")
			c.NotifyStatusTimerActive()
			Return False
		EndIf
	EndIf
	Return True
EndFunction

Function RecordTrialCooldown()
	DPTController c = Ctrl()
	_activeCooldownRem = c.ActionCooldownSec as Float
	c.NotifyStatusTimerActive()
EndFunction

Bool Function StartProposedMinigame(Int aiIndex, Bool abEnforceCooldown = True)
	DPTController c = Ctrl()
	If !CanStartProposedMinigame(abEnforceCooldown, False)
		Return False
	EndIf
	; Player initiated via Native Dialogue -> pass abSkipStartSpeech=True when coming from dialogue; Wheel keeps speech
	c.GetMinigameMgr().StartMinigameByIndex(aiIndex, abEnforceCooldown)
	Bool started = c.GetMinigameMgr().IsActive()
	If started && abEnforceCooldown
		RecordTrialCooldown()
	EndIf
	Return started
EndFunction
