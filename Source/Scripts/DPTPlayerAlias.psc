Scriptname DPTPlayerAlias extends ReferenceAlias

; Fixes R17: route load-game through DPTMCM (SKI_ConfigBase.OnGameReload) so SkyUI rebuilds MCM registration!
Event OnPlayerLoadGame()
	DPTMCM mcm = GetOwningQuest() as DPTMCM
	If mcm != None
		mcm.OnGameReload()
		Return
	EndIf
	DPTController ctrl = GetOwningQuest() as DPTController
	If ctrl != None
		ctrl.OnGameReload()
	EndIf
EndEvent
