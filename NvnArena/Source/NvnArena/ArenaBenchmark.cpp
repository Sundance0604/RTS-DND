#include "ArenaBenchmark.h"
#include "Arena.h"
#include "GameFramework/PlayerController.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"
#include "Misc/App.h"
#include "RHI.h"
#include "DynamicRHI.h"
#include "RHIStats.h"
#include "Windows/WindowsHWrapper.h"
#include "Windows/AllowWindowsPlatformTypes.h"
#include <dxgi1_4.h>
#include "Windows/HideWindowsPlatformTypes.h"

namespace {
void ReadBudget(double &Used, double &Budget) {
    // DXGI reports this process's local segment usage, including non-texture allocations.
    TRefCountPtr<IDXGIFactory1> Factory;
    if (FAILED(CreateDXGIFactory1(IID_PPV_ARGS(Factory.GetInitReference()))))
        return;
    for (UINT I = 0;; ++I) {
        TRefCountPtr<IDXGIAdapter1> Adapter;
        if (FAILED(Factory->EnumAdapters1(I, Adapter.GetInitReference())))
            break;
        DXGI_ADAPTER_DESC1 Desc{};
        if (FAILED(Adapter->GetDesc1(&Desc)) || GRHIAdapterName != Desc.Description)
            continue;
        TRefCountPtr<IDXGIAdapter3> Local;
        DXGI_QUERY_VIDEO_MEMORY_INFO Info{};
        if (SUCCEEDED(Adapter->QueryInterface(IID_PPV_ARGS(Local.GetInitReference()))) &&
            SUCCEEDED(Local->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &Info))) {
            Used = Info.CurrentUsage / 1048576.;
            Budget = Info.Budget / 1048576.;
        }
        break;
    }
}
} // namespace

bool FArenaBenchmark::Begin(FArena &G) {
    if (!Frame) {
        G.Model->Teams = G.Rules.Defaults(Run < 3 ? 3 : 8);
        const double Start = FPlatformTime::Seconds();
        G.Enter();
        SpawnMs = 1000 * (FPlatformTime::Seconds() - Start);
        if (!G.Playing || G.Bodies.ContainsByPredicate([](const FBodyView &B) { return !B.Player; })) {
            G.Require(false, TEXT("benchmark setup"));
            return false;
        }
        G.Sim.autoBlue = true;
        G.Sim.pause(false);
        Released = false;
        int W, H;
        G.PC->GetViewportSize(W, H);
        UE_LOG(LogTemp, Display, TEXT("S0: %dx%d roster=%d repeat=%d enter=%.2f ms since Init=%.2f ms"), W, H,
               G.State().size, Run % 3 + 1, SpawnMs, (FPlatformTime::Seconds() - StartTime) * 1000);
    }
    Now = FPlatformTime::Seconds();
    StepCount = 0;
    StepMs = MaxStep = 0;
    ++Frame;
    return true;
}

void FArenaBenchmark::Step(double Start) {
    double Ms = 1000 * (FPlatformTime::Seconds() - Start);
    Samples.Add(Ms);
    ++StepCount;
    StepMs += Ms;
    MaxStep = FMath::Max(MaxStep, Ms);
}

void FArenaBenchmark::End(FArena &G) {
    const double Tick = 1000 * (FPlatformTime::Seconds() - Now);
    if (Frame % 60 == 1) {
        RAM = FPlatformMemory::GetStats().UsedPhysical / 1048576.;
        ReadBudget(GPU, Budget);
    }
    Rows.Appendf(TEXT("%d,%d,%d,%llu,%d,%.4f,%.4f,%.5f,%.5f,%.4f,%.1f,%.1f,%.1f,%.3f,%d,%d,%d\n"),
                 G.State().size, Run % 3 + 1, Frame, G.State().step, StepCount,
                 Frame == 1 ? 0. : (Now - Last) * 1000, Tick, StepMs, MaxStep,
                 FPlatformTime::ToMilliseconds(RHIGetGPUFrameCycles()), RAM, GPU, Budget, SpawnMs,
                 int(!Released && G.Releases > 0), int(FApp::HasFocus()), GNumDrawCallsRHI[0]);
    Released |= G.Releases > 0;
    Last = Now;
    if (G.State().step < Steps && G.State().winner < 0)
        return;
    Samples.Sort();
    UE_LOG(LogTemp, Display, TEXT("S0: steps=%d rules_p95=%.5f ms releases=%d"), Samples.Num(),
           Samples[FMath::CeilToInt(.95 * Samples.Num()) - 1], G.Releases);
    Samples.Reset();
    Frame = 0;
    if (++Run < 6)
        return;
    const FString Base =
        FPaths::ProjectSavedDir() / TEXT("Tests") / (G.NoFX ? TEXT("S0-nofx") : TEXT("S0-fx"));
    if (!FFileHelper::SaveStringToFile(Rows, *(Base + TEXT(".csv"))) ||
        !FFileHelper::SaveStringToFile(G.Journal, *(Base + TEXT("-events.txt")))) {
        G.Require(false, TEXT("benchmark output"));
        return;
    }
    G.Finished = true;
    UE_LOG(LogTemp, Display, TEXT("S0: PASS"));
    FPlatformMisc::RequestExitWithStatus(false, 0);
}
