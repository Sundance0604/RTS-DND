#include "NvnIslandCommandlet.h"
#if WITH_EDITOR
#include "FileHelpers.h"
#include "Landscape.h"
#include "EngineUtils.h"
#include "Misc/Paths.h"
#include "HAL/FileManager.h"
#include "UObject/SavePackage.h"
#include "UObject/Package.h"
#endif

int32 UNvnIslandCommandlet::Main(const FString &Params) {
#if WITH_EDITOR
    // Export only the external landscape owner. Never resave the map, source brushes or
    // the 64 streaming proxies, which already contain the final render and collision data.
    UWorld *World = UEditorLoadingAndSavingUtils::LoadMap(TEXT("/Game/FirstPerson/Lvl_FirstPerson"));
    if (!World)
        return 1;
    for (TActorIterator<ALandscape> It(World); It; ++It) {
        ALandscape *Land = *It;
        UPackage *Package = Land->GetExternalPackage();
        if (!Package ||
            !Package->GetName().StartsWith(TEXT("/Game/__ExternalActors__/FirstPerson/Lvl_FirstPerson/")))
            return 2;
        int Count = 0;
        for (int I = 0; I < Land->GetEditLayers().Num(); ++I) {
            for (auto *Brush : Land->GetBrushesForLayer(I)) {
                if (Brush) {
                    Land->RemoveBrushFromLayer(I, Brush);
                    ++Count;
                }
            }
        }
        if (!Count)
            return 3;
        FString Dir = FPaths::ProjectSavedDir() / TEXT("IslandEditor/Runtime");
        IFileManager::Get().MakeDirectory(*Dir, true);
        const FString File = Dir / (FPaths::GetCleanFilename(Package->GetName()) + TEXT(".uasset"));
        FSavePackageArgs Args;
        Args.TopLevelFlags = RF_Standalone;
        Args.SaveFlags = SAVE_KeepDirty;
        if (!UPackage::SavePackage(Package, Land, *File, Args))
            return 4;
        UE_LOG(LogTemp, Display, TEXT("S1: exported landscape without %d brush references to %s"), Count,
               *File);
        return 0;
    }
    UE_LOG(LogTemp, Error, TEXT("S1: no loaded island landscape"));
#endif
    return 5;
}
