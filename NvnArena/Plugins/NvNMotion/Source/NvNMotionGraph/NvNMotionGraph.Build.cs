using UnrealBuildTool;
public class NvNMotionGraph : ModuleRules
{
    public NvNMotionGraph(ReadOnlyTargetRules Target) : base(Target)
    {
        PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
        PublicDependencyModuleNames.AddRange(new [] { "Core", "CoreUObject", "Engine", "NvNMotion", "UnrealEd", "AnimGraph", "BlueprintGraph", "KismetCompiler", "AnimGraphRuntime" });
    }
}
