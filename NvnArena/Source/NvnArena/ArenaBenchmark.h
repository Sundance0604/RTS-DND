#pragma once
#include "CoreMinimal.h"
#include "HAL/PlatformTime.h"

struct FArena;
struct FArenaBenchmark {
    static constexpr int Steps = 360;
    bool Begin(FArena &Game);
    void Step(double Start);
    void End(FArena &Game);

  private:
    int Run = 0, Frame = 0, StepCount = 0;
    double StartTime = FPlatformTime::Seconds(), Last = 0, Now = 0;
    double SpawnMs = 0, StepMs = 0, MaxStep = 0, RAM = 0, GPU = 0, Budget = 0;
    bool Released = false;
    FString Rows = TEXT("size,run,frame,step,steps,wall_ms,tick_ms,rules_ms,max_step_ms,gpu_ms,ram_mib,vram_"
                        "mib,budget_mib,spawn_ms,first_cast,foreground,draws\n");
    TArray<double> Samples;
};
