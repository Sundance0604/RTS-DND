using UnrealBuildTool;
public class NvnArena : ModuleRules
{
    public NvnArena(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.NoPCHs;
        bUseUnity = false;
        IWYUSupport = IWYUSupport.None;
        FPSemantics = FPSemanticsMode.Precise;
        PublicDependencyModuleNames.AddRange(new [] { "Core", "CoreUObject", "Engine", "InputCore",
            "Slate", "SlateCore", "Json", "JsonUtilities", "NvNMotion", "Niagara" });
        PublicSystemLibraries.Add("winsqlite3.lib");
    }
}
