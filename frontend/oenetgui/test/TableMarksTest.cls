USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TableMarksTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID MarksValuesThatReachALimit():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Marks:SaveRule("reads", "warning", 10).
        oApp:Marks:SaveRule("reads", "critical", 20).
        oApp:Marks:SaveRule("total", "warning", 5).
        oApp:AnswerStats("a:20:0:0:0,b:6:0:0:0,c:1:0:0:0,d:19:0:0:0,e:0:4:0:0").
        Assert:Equals("critical----warning critical,warning----warning warning,----warning warning,---- ,---- ", oApp:GetSeverities()).
        Assert:Equals(1, oApp:Monitor:View:CriticalCount).
        Assert:Equals(2, oApp:Monitor:View:WarningCount).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID BelongToOneDatabase():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Marks:TogglePin("a").
        oApp:Marks:SaveRule("reads", "warning", 10).
        oApp:Connector:ChooseDatabase("stock").
        Assert:IsFalse(oApp:Marks:IsPinned("a")).
        Assert:Equals(0, oApp:Marks:GetRules():Length).
        oApp:Connector:ChooseDatabase("sales").
        Assert:IsTrue(oApp:Marks:IsPinned("a")).
        Assert:IsFalse(oApp:Marks:IsPinned("A")).
        /* They stay when the address of the server changes, and after a restart */
        oApp:Servers:ChangeServer(oApp:Servers:ActiveId, "new", "http://new", "").
        oApp:Restart().
        Assert:IsTrue(oApp:Marks:IsPinned("a")).
        Assert:Equals(INT64(10), oApp:Marks:GetRules():GetJsonObject(1):GetInt64("limit")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReplacesSortsAndRemovesRules():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Marks:SaveRule("total", "warning", 5).
        oApp:Marks:SaveRule("reads", "warning", 10).
        oApp:Marks:SaveRule("reads", "critical", 20).
        oApp:Marks:SaveRule("reads", "warning", 11).
        Assert:Equals(3, oApp:Marks:GetRules():Length).
        Assert:Equals("critical", oApp:Marks:GetRules():GetJsonObject(1):GetCharacter("severity")).
        Assert:Equals(INT64(11), oApp:Marks:GetRules():GetJsonObject(2):GetInt64("limit")).
        oApp:Marks:RemoveRule("reads", "critical").
        oApp:Marks:RemoveRule("deletes", "critical").
        Assert:Equals(2, oApp:Marks:GetRules():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SkipsDamagedOnes():
        oApp = NEW TestApp("~{'lastServerId':'local','lastDatabase':'d','pins':~{'local::d':['a',1,null,'a']~},'thresholds':~{'local::d':[~{'metric':'reads','severity':'warning','limit':5~},~{'metric':'x','severity':'warning','limit':5~},~{'metric':'reads','severity':'bad','limit':5~},~{'metric':'total','severity':'warning','limit':0~},7]~}~}").
        Assert:IsTrue(oApp:Marks:IsPinned("a")).
        Assert:Equals(1, oApp:Marks:GetRules():Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NeedADatabase():
        oApp = NEW TestApp().
        oApp:Marks:TogglePin("a").
        oApp:Marks:SaveRule("reads", "warning", 1).
        Assert:IsFalse(oApp:Marks:IsPinned("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReadsOnlyPositiveWholeNumbers():
        Assert:Equals(INT64(1500), TableMarks:ParseLimit(" 1,500 ")).
        Assert:IsTrue(TableMarks:ParseLimit("") EQ ?).
        Assert:IsTrue(TableMarks:ParseLimit("0") EQ ?).
        Assert:IsTrue(TableMarks:ParseLimit("-5") EQ ?).
        Assert:IsTrue(TableMarks:ParseLimit("1.5") EQ ?).
        Assert:IsTrue(TableMarks:ParseLimit("5x") EQ ?).
        Assert:IsTrue(TableMarks:ParseLimit("99999999999999999999999") EQ ?).
    END METHOD.

END CLASS.
