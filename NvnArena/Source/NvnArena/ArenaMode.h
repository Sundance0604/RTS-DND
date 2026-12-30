#pragma once
#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "ArenaMode.generated.h"

struct FArena;
UCLASS()
class AArenaMode : public AGameModeBase {
    GENERATED_BODY()
  public:
    AArenaMode();
    void StartPlay() override;
    void Tick(float DeltaSeconds) override;
    void EndPlay(const EEndPlayReason::Type Reason) override;

  private:
    TSharedPtr<FArena> Arena;
};
