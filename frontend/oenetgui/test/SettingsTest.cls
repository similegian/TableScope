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
        oOther:SetText("lastDatabase", "stock").
        oApp:Preferences:SetPageSize(10).
        oApp:Restart().
        Assert:Equals("stock", oApp:Selection:DatabaseId).
        Assert:Equals(10, oApp:Preferences:PageSize).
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
