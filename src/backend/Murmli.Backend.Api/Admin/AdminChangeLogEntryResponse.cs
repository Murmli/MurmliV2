using System.Text.Json.Serialization;

namespace Murmli.Backend.Api.Admin;

[JsonPolymorphic(TypeDiscriminatorPropertyName = "area")]
[JsonDerivedType(typeof(BillingSettingLogEntryResponse), AdminChangeLogArea.BillingSettings)]
[JsonDerivedType(typeof(AiPriceLogEntryResponse), AdminChangeLogArea.AiPrices)]
[JsonDerivedType(typeof(AiModelLogEntryResponse), AdminChangeLogArea.AiModels)]
[JsonDerivedType(typeof(AiKeyLogEntryResponse), AdminChangeLogArea.AiKeys)]
[JsonDerivedType(typeof(AiPauseLogEntryResponse), AdminChangeLogArea.AiPause)]
[JsonDerivedType(typeof(AdminRoleLogEntryResponse), AdminChangeLogArea.AdminRole)]
[JsonDerivedType(typeof(AiLockLogEntryResponse), AdminChangeLogArea.AiLock)]
[JsonDerivedType(typeof(AccountLockLogEntryResponse), AdminChangeLogArea.AccountLock)]
[JsonDerivedType(typeof(CreditCorrectionLogEntryResponse), AdminChangeLogArea.CreditCorrections)]
[JsonDerivedType(typeof(MinimumAppVersionLogEntryResponse), AdminChangeLogArea.MinimumAppVersion)]
public abstract record AdminChangeLogEntryResponse
{
    public long ChangedAt { get; init; }

    public string? ChangedBy { get; init; }

    public string? Reason { get; init; }

    public AdminAccountNameResponse? Account { get; init; }
}
