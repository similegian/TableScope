USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS SettingsTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID RestoresWhatWasSaved():
        oApp = NEW TestApp().
        oApp:AddServer("alpha").
        oApp:Preferences:SetPageSize(25).
        oApp:Preferences:SetDarkMode(TRUE).
        oApp:Preferences:SetRefreshInterval(5).
        oApp:Restart().
        Assert:Equals("alpha", oApp:Servers:GetList():GetJsonObject(1):GetCharacter("name")).
        Assert:Equals(25, oApp:Preferences:PageSize).
        Assert:IsTrue(oApp:Preferences:DarkMode).
        Assert:Equals(5, oApp:Preferences:RefreshInterval).
        Assert:Equals(1, oApp:Settings:GetValues():GetInteger("version")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StartsWithDefaults():
        oApp = NEW TestApp().
        Assert:Equals("since_reset", oApp:Preferences:ComparisonWindow).
        Assert:Equals(50, oApp:Preferences:PageSize).
        Assert:Equals(0, oApp:Preferences:RefreshInterval).
        Assert:IsFalse(oApp:Preferences:HideInactive).
        Assert:IsFalse(oApp:Preferences:DarkMode).
        Assert:IsFalse(oApp:Settings:ShowSaveWarning).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID IgnoresDamagedPreferences():
        oApp = NEW TestApp("~{'prefs':~{'pageSize':7,'comparisonWindow':'x','hideInactive':'yes','autoRefreshIntervalSeconds':1,'windowPlace':'1,2,x,4'~}~}").
        Assert:Equals("", oApp:Preferences:WindowPlace).
        Assert:Equals("since_reset", oApp:Preferences:ComparisonWindow).
        Assert:Equals(50, oApp:Preferences:PageSize).
        Assert:Equals(0, oApp:Preferences:RefreshInterval).
        Assert:IsFalse(oApp:Preferences:HideInactive).
        oApp = NEW TestApp("~{'prefs':~{'pageSize':9223372036854775808~}~}").
        Assert:Equals(50, oApp:Preferences:PageSize).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsACopyOfADamagedFile():
        oApp = NEW TestApp("~{'servers':[").
        Assert:Equals(0, oApp:Servers:GetList():Length).
        oApp:AddServer("alpha").
        oApp:Restart().
        Assert:Equals(1, oApp:Servers:GetList():Length).
        Assert:IsTrue(System.IO.File:ReadAllText(oApp:FileName + ".damaged") BEGINS "~{").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsWhatAnotherCopyOfTheAppSaved():
        DEFINE VARIABLE oOther AS Settings NO-UNDO.
        oApp = NEW TestApp().
        oOther = NEW Settings(oApp:FileName).
        oOther:SetSelection(?, "stock", ?).
        oApp:Preferences:SetPageSize(10).
        oApp:Restart().
        Assert:Equals("stock", oApp:Selection:DatabaseId).
        Assert:Equals(10, oApp:Preferences:PageSize).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SavesTheSelectionOfOneCopyOfTheApp():
        DEFINE VARIABLE oOther AS App NO-UNDO.
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AddServer("beta").
        oOther = NEW App(oApp:FileName, oApp:Server).
        oOther:Servers:SelectServer(oApp:GetServerId("beta")).
        /* Nothing of the first server is left */
        Assert:IsFalse(oOther:Settings:GetValues():Has("lastDatabase")).
        oOther:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"stock"~}]'), JsonArray)).
        oOther:Selection:SelectDatabase("stock").
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        Assert:Equals(oApp:GetServerId("alpha"), oApp:Servers:ActiveId).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    /* When its own server is gone, or removed by itself */
    @Test.
    METHOD PUBLIC VOID LeavesTheSelectionOfAnotherCopyOfTheApp():
        DEFINE VARIABLE oOther AS App       NO-UNDO.
        DEFINE VARIABLE cAlpha AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cBeta  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        DO i = 1 TO 2:
            oApp = NEW TestApp().
            oApp:OpenMonitor().
            oApp:AddServer("beta").
            oApp:Selection:SelectSession(7).
            ASSIGN
                cAlpha = oApp:GetServerId("alpha")
                cBeta  = oApp:GetServerId("beta")
                oOther = NEW App(oApp:FileName, oApp:Server).
            oOther:Servers:SelectServer(cBeta).
            oOther:Selection:SetSessions(?).
            oOther:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"stock"~}]'), JsonArray)).
            oOther:Selection:SelectDatabase("stock").
            IF i EQ 1 THEN DO:
                oOther:Servers:RemoveServer(cAlpha).
                oApp:AddServer("gamma").
            END.
            ELSE oApp:Servers:RemoveServer(cAlpha).
            Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
            /* As the screen does then */
            oApp:Selection:SetSessions(?).
            oApp:Restart().
            Assert:Equals(cBeta, oApp:Servers:ActiveId).
            Assert:Equals("stock", oApp:Selection:DatabaseId).
        END.
    END METHOD.

    /* Also if both copies change the same kind of setting */
    @Test.
    METHOD PUBLIC VOID AddsToWhatAnotherCopyOfTheAppSaved():
        DEFINE VARIABLE oOther AS App       NO-UNDO.
        DEFINE VARIABLE cId    AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AddServer("beta").
        cId    = oApp:GetServerId("beta").
        oOther = NEW App(oApp:FileName, oApp:Server).
        oOther:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"sales"~}]'), JsonArray)).

        oApp:Preferences:SetDarkMode(TRUE).
        oOther:Preferences:SetRefreshInterval(3).
        oApp:AddServer("gamma").
        oOther:Servers:AddServer("delta", "http://delta", "").
        oOther:Servers:RemoveServer(cId).
        oApp:Marks:TogglePin("a").
        oOther:Marks:TogglePin("a").
        oOther:Marks:TogglePin("b").
        oApp:Marks:SaveRule("reads", "warning", 5).
        oOther:Marks:SaveRule("reads", "critical", 9).

        oApp:Restart().
        Assert:IsTrue(oApp:Preferences:DarkMode).
        Assert:Equals(3, oApp:Preferences:RefreshInterval).
        Assert:Equals(3, oApp:Servers:GetList():Length).
        Assert:IsTrue(oApp:GetServerId("gamma") NE ? AND oApp:GetServerId("delta") NE ? AND oApp:GetServerId("beta") EQ ?).
        oApp:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"sales"~}]'), JsonArray)).
        Assert:IsTrue(oApp:Marks:IsPinned("a") AND oApp:Marks:IsPinned("b")).
        Assert:Equals(2, oApp:Marks:GetRules():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID WarnsIfSavingFailsButKeepsTheChanges():
        oApp = NEW TestApp("~{~}").
        System.IO.File:SetAttributes(oApp:FileName, System.IO.FileAttributes:ReadOnly).
        oApp:AddServer("alpha").
        oApp:Preferences:SetPageSize(10).
        Assert:IsTrue(oApp:Settings:ShowSaveWarning).
        Assert:Equals(1, oApp:Servers:GetList():Length).
        Assert:IsTrue(oApp:Settings:GetValues():Has("servers")).
        oApp:Settings:DismissSaveWarning().
        oApp:Preferences:SetPageSize(25).
        Assert:IsFalse(oApp:Settings:ShowSaveWarning).
        Assert:Equals(25, oApp:Preferences:PageSize).
        /* Everything is saved once that works again */
        System.IO.File:SetAttributes(oApp:FileName, System.IO.FileAttributes:Normal).
        oApp:Preferences:SetHideInactive(TRUE).
        oApp:Restart().
        Assert:Equals(1, oApp:Servers:GetList():Length).
        Assert:Equals(25, oApp:Preferences:PageSize).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsNamesInOtherScripts():
        DEFINE VARIABLE cName AS CHARACTER NO-UNDO.
        cName = "t" + CHR(50083, "UTF-8", "UTF-8") + "ble".
        oApp = NEW TestApp().
        oApp:Servers:AddServer(cName, "http://a", "").
        oApp:Restart().
        Assert:Equals(cName, oApp:Servers:GetList():GetJsonObject(1):GetCharacter("name")).
    END METHOD.

END CLASS.
