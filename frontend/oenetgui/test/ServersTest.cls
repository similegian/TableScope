USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS ServersTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID AddsAndSelects():
        DEFINE VARIABLE cId AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        cId = oApp:AddServer("alpha").
        Assert:IsTrue(oApp:AddServer("beta") NE cId).
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        Assert:IsTrue(oApp:Servers:SelectServer(cId)).
        Assert:IsFalse(oApp:Servers:SelectServer("none")).
        oApp:Restart().
        Assert:Equals(cId, oApp:Servers:ActiveId).
        Assert:Equals("alpha", oApp:Servers:GetName(cId)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TidiesNameAndAddress():
        oApp = NEW TestApp().
        Assert:Equals("", oApp:Servers:AddServer("  Main  ", " HTTPS://User:pw@DB.example.com:8443/Path/ ", "")).
        Assert:Equals("Main", oApp:Servers:GetList():GetJsonObject(1):GetCharacter("name")).
        /* Assert ignores upper and lower case */
        Assert:IsTrue(COMPARE("https://db.example.com:8443/Path", "EQ", oApp:Servers:GetBaseUrl(oApp:GetServerId("Main")), "CASE-SENSITIVE")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AcceptsAddresses():
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DEFINE VARIABLE c AS CHARACTER NO-UNDO INITIAL "http://localhost:3001 https://db.example.co.uk:8080 http://192.168.1.1:3000 http://h/tablescope/web".
        oApp = NEW TestApp().
        DO i = 1 TO NUM-ENTRIES(c, " "):
            Assert:Equals("", oApp:Servers:AddServer(STRING(i), ENTRY(i, c, " "), "")).
            Assert:Equals(ENTRY(i, c, " "), oApp:Servers:GetBaseUrl(oApp:GetServerId(STRING(i)))).
        END.
        /* .NET writes this one in its long form */
        Assert:Equals("", oApp:Servers:AddServer("ipv6", "https://[::1]:3000", "")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesWithAReason():
        oApp = NEW TestApp().
        oApp:AddServer("alpha").
        Assert:IsTrue(oApp:Servers:AddServer(" ", "http://b", "") MATCHES "*cannot be empty*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "not a url", "") MATCHES "*valid HTTP*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "ftp://b", "") MATCHES "*valid HTTP*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "", "") MATCHES "*valid HTTP*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "http://b?x=1", "") MATCHES "*must end before*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "http://b#x", "") MATCHES "*must end before*").
        Assert:IsTrue(oApp:Servers:AddServer("ALPHA", "http://b", "") MATCHES "*name*already exists*").
        Assert:IsTrue(oApp:Servers:AddServer("b", "http://alpha:3001/", "") MATCHES "*URL*already exists*").
        Assert:IsTrue(oApp:Servers:AddServer(Servers:LocalName, "http://b", "") MATCHES "*already exists*").
        Assert:IsTrue(oApp:Servers:ChangeServer("none", "b", "http://b", "") MATCHES "*no longer saved*").
        Assert:Equals(1, oApp:Servers:GetList():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ChangesInPlace():
        DEFINE VARIABLE cId AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        oApp = NEW TestApp().
        cId = oApp:AddServer("alpha").
        oApp:AddServer("beta").
        oApp:Servers:SelectServer(cId).
        i = oApp:Servers:SelectionVersion.
        Assert:Equals("", oApp:Servers:ChangeServer(cId, "First", "http://alpha:3001", "x")).
        Assert:Equals(i, oApp:Servers:SelectionVersion).
        Assert:Equals("First", oApp:Servers:GetList():GetJsonObject(1):GetCharacter("name")).
        /* The data on screen came from the old address */
        Assert:Equals("", oApp:Servers:ChangeServer(cId, "First", "http://alpha:3002", "x")).
        Assert:Equals(i + 1, oApp:Servers:SelectionVersion).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ForgetsARemovedServer():
        DEFINE VARIABLE cId AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        cId = oApp:AddServer("alpha").
        oApp:Servers:SelectServer(cId).
        oApp:Servers:RemoveServer(cId).
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        oApp:Restart().
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        Assert:Equals(0, oApp:Servers:GetList():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SkipsDamagedServers():
        oApp = NEW TestApp("~{'servers':[1,null,~{'id':'u','name':'U','baseUrl':'not a url','description':''~},~{'id':'v','name':'V','baseUrl':'http://v/web?x=1','description':''~},~{'id':'x'~},~{'id':'a','name':'A','baseUrl':'http://a','description':''~},~{'id':'a','name':'B','baseUrl':'http://b','description':''~}],'lastServerId':'x'~}").
        Assert:Equals(1, oApp:Servers:GetList():Length).
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ChecksWhatAnotherCopyOfTheAppSaved():
        DEFINE VARIABLE oOther AS Servers   NO-UNDO.
        DEFINE VARIABLE cId    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        oApp   = NEW TestApp().
        oOther = NEW Servers(NEW Settings(oApp:FileName)).
        cId    = oApp:AddServer("alpha").
        oApp:Servers:SelectServer(cId).
        Assert:IsTrue(oOther:AddServer("alpha", "http://b", "") MATCHES "*name*already exists*").
        Assert:IsTrue(oOther:AddServer("b", "http://alpha:3001", "") MATCHES "*URL*already exists*").
        /* A server that was removed there does not come back, also if it is used here */
        oOther:RemoveServer(cId).
        i = oApp:Servers:SelectionVersion.
        Assert:IsTrue(oApp:Servers:ChangeServer(cId, "First", "http://alpha:3001", "") MATCHES "*no longer saved*").
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        Assert:IsTrue(oApp:Servers:SelectionVersion GT i).
        oApp:Restart().
        Assert:Equals(0, oApp:Servers:GetList():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AlwaysHasTheDatabasesOfThisSession():
        oApp = NEW TestApp().
        Assert:IsTrue(oApp:Servers:SelectServer(Servers:LocalId)).
        oApp:Servers:RemoveServer(Servers:LocalId).
        oApp:Restart().
        Assert:Equals(Servers:LocalId, oApp:Servers:ActiveId).
        Assert:Equals(0, oApp:Servers:GetList():Length).
    END METHOD.

END CLASS.
