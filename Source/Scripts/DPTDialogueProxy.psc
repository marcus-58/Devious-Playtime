Scriptname DPTDialogueProxy extends TopicInfo Hidden

; --- Public Show Town NPC Flirt (End Fragment) ---
Function Fragment_2(ObjectReference akSpeakerRef)
	Actor speaker = akSpeakerRef as Actor
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None && speaker != None
		ctrl.GetMinigameMgr().OnPublicShowNpcFlirt(speaker)
	EndIf
EndFunction

; --- Arrangement & Session Control ---
Function Fragment_ContractAgree(ObjectReference akSpeakerRef)
	Actor speaker = akSpeakerRef as Actor
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None && speaker != None
		ctrl.EstablishContract(speaker)
	EndIf
EndFunction

Function Fragment_StartDedicated(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.25)
		ctrl.StartDedicatedSession()
	EndIf
EndFunction

Function Fragment_StartTravel(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.25)
		ctrl.StartTravelLoop()
	EndIf
EndFunction

Function Fragment_EndSessionKeep(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.EndSession(False, False)
	EndIf
EndFunction

Function Fragment_TerminateKeep(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.TerminateContract(False)
	EndIf
EndFunction

Function Fragment_TerminateStrip(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.TerminateContract(True)
	EndIf
EndFunction

; --- Negotiation Sub-Tree (Begin Fragments: update Globals immediately before TCLT refresh) ---
Function Fragment_SetTonePlayful(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetToneFromDialogue(0)
	EndIf
EndFunction

Function Fragment_SetToneStrict(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetToneFromDialogue(1)
	EndIf
EndFunction

Function Fragment_SetStratFlirt(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetStrategyFromDialogue(0)
	EndIf
EndFunction

Function Fragment_SetStratExposed(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetStrategyFromDialogue(1)
	EndIf
EndFunction

Function Fragment_SetStratChastity(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetStrategyFromDialogue(2)
	EndIf
EndFunction

Function Fragment_SetRuleSub(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetRuleModeFromDialogue(0)
	EndIf
EndFunction

Function Fragment_SetRuleDom(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetRuleModeFromDialogue(1)
	EndIf
EndFunction

Function Fragment_SetTitleName(ObjectReference akSpeakerRef)
	Actor speaker = akSpeakerRef as Actor
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetTitleCustomFromDialogue(speaker, True)
	EndIf
EndFunction

Function Fragment_SetTitleDefault(ObjectReference akSpeakerRef)
	Actor speaker = akSpeakerRef as Actor
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetTitleCustomFromDialogue(speaker, False)
	EndIf
EndFunction

Function Fragment_SetSwMercy(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetSafewordFromDialogue("Mercy")
	EndIf
EndFunction

Function Fragment_SetSwSovngarde(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetSafewordFromDialogue("Sovngarde")
	EndIf
EndFunction

Function Fragment_SetSwRed(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.SetSafewordFromDialogue("Red")
	EndIf
EndFunction

; --- Minigame Proposal Sub-Tree (Begin Fragments: populate ritual globals so native TCLT briefing/repeat loop opens cleanly!) ---
Function Fragment_StartMG0(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.GetDirector().PreparePlayerMinigameBriefing(0)
	EndIf
EndFunction

Function Fragment_StartMG1(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.GetDirector().PreparePlayerMinigameBriefing(1)
	EndIf
EndFunction

Function Fragment_StartMG2(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.GetDirector().PreparePlayerMinigameBriefing(2)
	EndIf
EndFunction

Function Fragment_StartMG3(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.GetDirector().PreparePlayerMinigameBriefing(3)
	EndIf
EndFunction

Function Fragment_StartMG4(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.GetDirector().PreparePlayerMinigameBriefing(4)
	EndIf
EndFunction

; --- Active Playtime Dialogue Double-Insurance (End Fragments) ---
Function Fragment_ActBeg(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.GetMenuMgr().RunDialogueActiveAction(0)
	EndIf
EndFunction

Function Fragment_ActPerm(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.GetMenuMgr().RunDialogueActiveAction(1)
	EndIf
EndFunction

Function Fragment_ActBrat(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.GetMenuMgr().RunDialogueActiveAction(2)
	EndIf
EndFunction

Function Fragment_ActServe(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.20)
		ctrl.GetMenuMgr().RunDialogueActiveAction(3)
	EndIf
EndFunction

Function Fragment_ActStatus(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetMenuMgr().RunDialogueActiveAction(5)
	EndIf
EndFunction

; --- Fixes #18: Begin Fragment so Safeword halts everything IMMEDIATELY without waiting for NPC line! ---
Function Fragment_ActSafeword(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.TriggerSafeword()
	EndIf
EndFunction

; --- Blocking Post-Round Check-In Dialogue Choices (Replaces ContinuePromptMsg MessageBox!) ---
Function Fragment_ContinueRound(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnContinueDialogueChoice(0)
	EndIf
EndFunction

Function Fragment_ContinueRestStrip(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnContinueDialogueChoice(1)
	EndIf
EndFunction

Function Fragment_ContinueRestKeep(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnContinueDialogueChoice(2)
	EndIf
EndFunction

; --- Blocking Ritual 1: Punishment Sentencing Commit (Pure RP Reaction -> Commit Punishment + Quest!) ---
Function Fragment_PunishCommit(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnPunishRitualCommit()
	EndIf
EndFunction

; --- Blocking Ritual 2: Director Minigame Proposal Accept / Decline ---
Function Fragment_RitualMGAccept(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnMinigameRitualChoice(True)
	EndIf
EndFunction

Function Fragment_RitualMGDecline(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnMinigameRitualChoice(False)
	EndIf
EndFunction

; --- Blocking Ritual 3: Orgasm Permission / Reward Delivery Choice ---
Function Fragment_RewardSexLab(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnRewardRitualChoice(0)
	EndIf
EndFunction

Function Fragment_RewardToys(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnRewardRitualChoice(1)
	EndIf
EndFunction

Function Fragment_RewardStayDenied(ObjectReference akSpeakerRef)
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		Utility.Wait(0.15)
		ctrl.GetDirector().OnRewardRitualChoice(2)
	EndIf
EndFunction
