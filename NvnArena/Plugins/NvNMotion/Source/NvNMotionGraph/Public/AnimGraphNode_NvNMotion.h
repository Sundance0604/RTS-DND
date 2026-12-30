#pragma once
#include "CoreMinimal.h"
#include "AnimGraphNode_Base.h"
#include "Kismet/BlueprintFunctionLibrary.h"
#include "NvNPlayback.h"
#include "AnimGraphNode_NvNMotion.generated.h"

UCLASS()
class NVNMOTIONGRAPH_API UAnimGraphNode_NvNMotion : public UAnimGraphNode_Base
{
    GENERATED_BODY()
public:
    UPROPERTY(EditAnywhere,Category="Settings") FAnimNode_NvNMotion Node;
    virtual FText GetNodeTitle(ENodeTitleType::Type Type) const override { return FText::FromString(TEXT("NvN Motion")); }
    virtual FText GetTooltipText() const override { return FText::FromString(TEXT("Native clip, transition and grip evaluation")); }
    virtual FString GetNodeCategory() const override { return TEXT("NvN"); }
};

UCLASS()
class NVNMOTIONGRAPH_API UNvNGraphTools : public UBlueprintFunctionLibrary
{
    GENERATED_BODY()
public:
    UFUNCTION(BlueprintCallable,Category="NvN") static bool InstallNode(UAnimBlueprint* Blueprint);
};
