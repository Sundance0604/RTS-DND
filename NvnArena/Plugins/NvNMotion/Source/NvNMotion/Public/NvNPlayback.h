#pragma once
#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "Animation/AnimInstance.h"
#include "Animation/AnimNodeBase.h"
#include "Animation/AnimSequence.h"
#include "Animation/AnimMontage.h"
#include "Animation/AnimNotifies/AnimNotify.h"
#include "NvNPlayback.generated.h"

UCLASS(BlueprintType)
class NVNMOTION_API UNvNMotionSet : public UDataAsset
{
    GENERATED_BODY()
public:
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") int32 RoleId = 0;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") FName BodyId;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") TMap<FName,TObjectPtr<UAnimSequence>> Clips;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") TMap<FName,FString> SourceKeys;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") TMap<FName,float> AttackMarkers;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") TMap<FName,TObjectPtr<UAnimMontage>> Actions;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") TMap<int32,TObjectPtr<UAnimMontage>> Skills;
    UAnimSequence* Find(FName Key) const { return Clips.FindRef(Key).Get(); }
};

DECLARE_DYNAMIC_MULTICAST_DELEGATE_TwoParams(FNvNContact,FName,Clip,float,TimeSeconds);

// One clock for a whole modular character. Kept alive across wardrobe changes.
UCLASS(BlueprintType)
class NVNMOTION_API UNvNPlayback : public UObject
{
    GENERATED_BODY()
public:
    UPROPERTY(BlueprintReadOnly,Category="NvN") TObjectPtr<UNvNMotionSet> Library;
    UPROPERTY(BlueprintReadOnly,Category="NvN") FName Clip;
    UPROPERTY(BlueprintReadOnly,Category="NvN") float Seconds=0;
    UPROPERTY(BlueprintReadOnly,Category="NvN") float Duration=0;
    UPROPERTY(BlueprintReadOnly,Category="NvN") float BlendSeconds=0;
    UPROPERTY(BlueprintReadOnly,Category="NvN") bool Running=true;
    UPROPERTY(BlueprintReadOnly,Category="NvN") FName Follow;
    UPROPERTY(BlueprintReadOnly,Category="NvN") TArray<FName> Pending;
    UPROPERTY(BlueprintReadOnly,Category="NvN") FString Failure;
    UPROPERTY(BlueprintReadOnly,Category="NvN") int32 ContactCount=0;
    UPROPERTY(BlueprintAssignable,Category="NvN") FNvNContact AttackContact;
    UPROPERTY(BlueprintReadWrite,Category="NvN") bool EnableGrip=false;
    UPROPERTY(BlueprintReadWrite,Category="NvN") FName MainHand;
    UPROPERTY(BlueprintReadWrite,Category="NvN") FName OffHand;
    UPROPERTY(BlueprintReadWrite,Category="NvN") float PlayRate=1;
    UPROPERTY(BlueprintReadWrite,Category="NvN") FName EndMode=TEXT("loop");
    UFUNCTION(BlueprintCallable,Category="NvN") bool PlayClip(UNvNMotionSet* Set,FName Name,float Fade=0.18f,float Phase=0.f);
    UFUNCTION(BlueprintCallable,Category="NvN") void Scrub(float TimeSeconds);
    UFUNCTION(BlueprintCallable,Category="NvN") void SetRunning(bool Enabled);
    UFUNCTION(BlueprintCallable,Category="NvN") void PlayChain();
    UFUNCTION(BlueprintCallable,Category="NvN") void Advance(float DeltaSeconds);
    UFUNCTION(BlueprintPure,Category="NvN") bool Blending() const { return Seconds<BlendSeconds; }
    UFUNCTION(BlueprintCallable,Category="NvN") bool Present(USkeletalMeshComponent* Body,TSubclassOf<UAnimInstance> AnimClass,USkeletalMeshComponent* Head,USkeletalMeshComponent* Hair);
    uint32 Serial=0;
private:
    bool Start(UNvNMotionSet* Set,FName Name,float Fade,float Phase=0);
    FName RunName() const;
};

DECLARE_DYNAMIC_MULTICAST_DELEGATE_ThreeParams(FNvNCue,FName,Event,FName,Action,int32,SkillId);

UCLASS(meta=(DisplayName="NvN Cue"))
class NVNMOTION_API UAnimNotify_NvNCue : public UAnimNotify
{
    GENERATED_BODY()
public:
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") FName EventName=TEXT("Contact");
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") FName Action;
    UPROPERTY(EditAnywhere,BlueprintReadOnly,Category="NvN") int32 SkillId=INDEX_NONE;
    virtual FString GetNotifyName_Implementation() const override;
    virtual void Notify(USkeletalMeshComponent* MeshComp,UAnimSequenceBase* Animation,const FAnimNotifyEventReference& Reference) override;
};

UCLASS(Blueprintable,Transient)
class NVNMOTION_API UNvNAnimInstance : public UAnimInstance
{
    GENERATED_BODY()
public:
    UPROPERTY(BlueprintReadOnly,Transient,Category="NvN") TObjectPtr<UNvNPlayback> Player;
    UFUNCTION(BlueprintCallable,Category="NvN") UNvNPlayback* CreatePlayer();
    UPROPERTY(BlueprintAssignable,Category="NvN") FNvNCue OnCue;
    UFUNCTION(BlueprintCallable,Category="NvN") float PlayAction(UNvNMotionSet* Set,FName Action,float Rate=1.f);
    UFUNCTION(BlueprintCallable,Category="NvN") float PlaySkill(UNvNMotionSet* Set,int32 SkillId,float Rate=1.f);
    virtual void NativeUpdateAnimation(float DeltaSeconds) override;
};

USTRUCT(BlueprintInternalUseOnly)
struct NVNMOTION_API FAnimNode_NvNMotion : public FAnimNode_Base
{
    GENERATED_BODY()
    virtual bool HasPreUpdate() const override { return true; }
    virtual void PreUpdate(const UAnimInstance* Instance) override;
    virtual void Initialize_AnyThread(const FAnimationInitializeContext& Context) override;
    virtual void Update_AnyThread(const FAnimationUpdateContext& Context) override {}
    virtual void Evaluate_AnyThread(FPoseContext& Output) override;
private:
    UPROPERTY(Transient) TObjectPtr<UAnimSequence> Sequence;
    float Time=0, Alpha=1;
    uint32 Stamp=0, LastStamp=0;
    bool TwoHanded=false;
    TArray<FTransform> Previous, Displayed;
};
