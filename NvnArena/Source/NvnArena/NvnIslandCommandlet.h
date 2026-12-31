#pragma once
#include "CoreMinimal.h"
#include "Commandlets/Commandlet.h"
#include "NvnIslandCommandlet.generated.h"

UCLASS()
class UNvnIslandCommandlet : public UCommandlet {
    GENERATED_BODY()
  public:
    int32 Main(const FString &Params) override;
};
