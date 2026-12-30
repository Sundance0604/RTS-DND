using UnrealBuildTool;
public class NvnArenaEditorTarget : TargetRules
{
    public NvnArenaEditorTarget(TargetInfo Target) : base(Target)
    {
        Type = TargetType.Editor;
        DefaultBuildSettings = BuildSettingsVersion.V7;
        IncludeOrderVersion = EngineIncludeOrderVersion.Unreal5_8;
        ExtraModuleNames.Add("NvnArena");
    }
}
