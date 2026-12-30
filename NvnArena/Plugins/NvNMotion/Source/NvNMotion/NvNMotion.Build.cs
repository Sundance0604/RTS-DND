using UnrealBuildTool;
public class NvNMotion : ModuleRules
{
    public NvNMotion(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new [] { "Core", "CoreUObject", "Engine", "AnimGraphRuntime", "AnimationCore" });
    }
}
