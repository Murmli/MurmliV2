namespace Murmli.Backend.Api.Admin;

public sealed record CreditCorrectionLogEntryResponse(int Amount) : AdminChangeLogEntryResponse;
