using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Extensions;

namespace Murmli.Backend.Sync.DataTypes;

public abstract class SyncDataType
{
    private protected SyncDataType() { }

    public string Name => Definition.Name;

    public string ScopeKind => Definition.ScopeKind;

    public bool IsScopeRoot => Definition.MaximumOwnedScopesPerAccount is not null;

    public bool IsScopeSingleton => Definition.IsScopeSingleton;

    public bool IsWrittenOnlyByServer => Definition.IsWrittenOnlyByServer;

    internal bool UsesScopeIdAsRecordId => IsScopeRoot || IsScopeSingleton;

    public virtual SyncMemberRole MinimumRole(SyncCommandKind kind) => SyncMemberRole.Member;

    internal abstract SyncDataTypeDefinition Definition { get; }

    internal abstract IReadOnlyList<string> Validate(IModel model);

    internal abstract SyncFieldChanges? ParseFields(JsonElement fields, SyncCommandKind kind, bool isServerWrite);

    internal abstract Task<SyncRecord?> FindTrackedAsync(MurmliDbContext context, Guid recordId, CancellationToken cancellationToken);

    internal abstract Task<int> CountInScopeAsync(MurmliDbContext context, Guid scopeId, CancellationToken cancellationToken);

    internal abstract Task<string> ReadScopeLabelAsync(MurmliDbContext context, Guid scopeId, CancellationToken cancellationToken);

    internal abstract Task<IReadOnlySet<Guid>> ReadReferencedMemberIdsAsync(
        MurmliDbContext context,
        Guid scopeId,
        IReadOnlyCollection<Guid> memberIds,
        CancellationToken cancellationToken
    );

    internal abstract SyncRecord CreateRecord(Guid recordId, Guid scopeId);

    internal abstract IReadOnlySet<string> ApplyChanges(SyncRecord record, SyncFieldChanges changes, DateTimeOffset commandTime, bool isNew);

    internal abstract SyncRuleDecision EvaluateRules(SyncRecord record, SyncRuleInput input);

    internal abstract void ApplyFills(SyncRecord record, bool isNew, DateTimeOffset commandTime, Guid? actingMemberId, bool isSystemWrite);

    internal abstract string GetPrimaryKeyName(MurmliDbContext context);

    internal abstract Task WriteRecordsAsync(
        MurmliDbContext context,
        Guid scopeId,
        long afterVersion,
        Guid[] includedIds,
        Utf8JsonWriter writer,
        ISet<Guid> writtenIds,
        CancellationToken cancellationToken
    );
}

public abstract class SyncDataType<TRecord> : SyncDataType
    where TRecord : SyncRecord, new()
{
    internal sealed override SyncDataTypeDefinition Definition => Layout.Definition;

    private SyncDataTypeLayout<TRecord> Layout => field ??= BuildLayout();

    private string DisplayName => $"'{Name}' ({GetType().Name})";

    protected abstract void Define(SyncDataTypeBuilder<TRecord> type);

    protected virtual SyncRuleDecision Evaluate(SyncRuleContext<TRecord> context) => SyncRuleDecision.Continue;

    internal sealed override IReadOnlyList<string> Validate(IModel model)
    {
        var errors = new List<string>();
        if (Definition.MaximumRecordsPerScope < 1)
        {
            errors.Add($"The data type {DisplayName} must call MaximumRecordsPerScope with a value of at least 1.");
        }

        if (Definition.MaximumOwnedScopesPerAccount < 1)
        {
            errors.Add($"The data type {DisplayName} must call ScopeRoot with a value of at least 1.");
        }

        if (Definition.MaximumMembersPerScope < 2)
        {
            errors.Add($"The data type {DisplayName} must call ScopeRoot with at least 2 members per scope, because the owner counts.");
        }

        if (Definition.IsScopeSingleton && Definition.MaximumOwnedScopesPerAccount is not null)
        {
            errors.Add($"The data type {DisplayName} calls both SingletonInScope and ScopeRoot.");
        }

        if (IsScopeRoot && Layout.ScopeLabel is null)
        {
            errors.Add($"The data type {DisplayName} is a scope root, so it must call ScopeLabel.");
        }
        else if (!IsScopeRoot && Layout.ScopeLabel is not null)
        {
            errors.Add($"The data type {DisplayName} calls ScopeLabel, which only a scope root may.");
        }

        var createRole = MinimumRole(SyncCommandKind.Create);
        var setFieldsRole = MinimumRole(SyncCommandKind.SetFields);
        if (SyncMemberRole.Known.Any(role => role.Satisfies(createRole) && !role.Satisfies(setFieldsRole)))
        {
            errors.Add(
                $"The data type {DisplayName} requires the role '{createRole.Key}' for create, which does not satisfy the role '{setFieldsRole.Key}' for setFields, although a create on an existing record applies as setFields."
            );
        }

        if (Definition.IsWrittenOnlyByServer)
        {
            if (Layout.Groups.Count > 0 || Layout.CreateOnlyFields.Count > 0)
            {
                errors.Add($"The data type {DisplayName} is written only by the server, so it must not declare Field, Group or CreateOnly.");
            }

            if (Layout.ServerFields.Count == 0)
            {
                errors.Add($"The data type {DisplayName} is written only by the server, so it must declare at least one ServerField.");
            }
        }
        else if (Layout.Groups.Count == 0)
        {
            errors.Add($"The data type {DisplayName} declares no field group.");
        }

        foreach (var fieldName in GetDuplicates(Layout.Fields.Select(field => field.Name)))
        {
            errors.Add($"The data type {DisplayName} declares the field '{fieldName}' more than once.");
        }

        var boundProperties = Layout
            .Fields.Select(field => field.PropertyName)
            .Concat(Layout.Groups.Select(group => group.ChangedAtPropertyName));
        foreach (var propertyName in GetDuplicates(boundProperties))
        {
            errors.Add($"The data type {DisplayName} binds the property {propertyName} more than once.");
        }

        var deviceFields = Layout.Groups.SelectMany(group => group.Fields).Concat(Layout.CreateOnlyFields.Values).ToList();
        foreach (var field in deviceFields.Where(field => !field.HasDefaultOnCreate && !field.IsRequiredOnCreate))
        {
            errors.Add($"The field '{field.Name}' of the data type {DisplayName} has no default on create, so it must be RequiredOnCreate.");
        }

        foreach (var field in deviceFields.Where(field => field.IsMemberReference))
        {
            errors.Add($"The field '{field.Name}' of the data type {DisplayName} is a member reference, which only a server field can be.");
        }

        foreach (var field in Layout.ServerFields)
        {
            var fillTypeName = field.Fill switch
            {
                SyncServerFill.CommandTimeOnCreate or SyncServerFill.CommandTimeOnApply when field.ValueType != typeof(DateTimeOffset) => "DateTimeOffset",
                SyncServerFill.ActingMemberOnCreate or SyncServerFill.ActingMemberOnApply when field.ValueType != typeof(Guid?) => "Guid?",
                _ => null,
            };
            if (fillTypeName is not null)
            {
                errors.Add(
                    $"The server field '{field.Name}' of the data type {DisplayName} uses the fill {field.Fill}, which needs a property of type {fillTypeName}, but its property {field.PropertyName} has another type."
                );
            }

            if (!field.HasDefaultOnCreate && field.Fill is not (SyncServerFill.CommandTimeOnCreate or SyncServerFill.CommandTimeOnApply))
            {
                errors.Add(
                    $"The server field '{field.Name}' of the data type {DisplayName} has no default on create, so it needs the fill CommandTimeOnCreate or CommandTimeOnApply."
                );
            }
        }

        var entityType = model.FindEntityType(typeof(TRecord));
        if (entityType is null)
        {
            errors.Add($"The entity type {typeof(TRecord).Name} of the data type {DisplayName} is not mapped in the model.");
            return errors;
        }

        foreach (var field in Layout.Fields)
        {
            var property = entityType.FindProperty(field.PropertyName);
            if (property is null)
            {
                errors.Add($"The property {field.PropertyName} of the field '{field.Name}' of the data type {DisplayName} is not mapped in the model.");
            }
            else if (property.IsNullable != field.IsNullable)
            {
                errors.Add(
                    $"The field '{field.Name}' of the data type {DisplayName} is {(field.IsNullable ? "nullable" : "not nullable")}, but its property {field.PropertyName} is {(property.IsNullable ? "nullable" : "required")} in the model."
                );
            }
        }

        var memberReferencePropertyNames = Layout
            .ServerFields.Where(field => field.IsMemberReference)
            .Select(field => field.PropertyName)
            .ToHashSet(StringComparer.Ordinal);
        foreach (
            var foreignKey in entityType
                .GetForeignKeys()
                .Where(foreignKey => foreignKey.PrincipalEntityType.ClrType == typeof(SyncMemberEntry))
        )
        {
            if (foreignKey.Properties is not [var property] || !memberReferencePropertyNames.Contains(property.Name))
            {
                errors.Add(
                    $"The foreign key {foreignKey.GetConstraintName()} of the data type {DisplayName} references member entries, but its property {string.Join(", ", foreignKey.Properties.Select(foreignKeyProperty => foreignKeyProperty.Name))} binds no MemberReference server field."
                );
            }
        }

        foreach (var group in Layout.Groups)
        {
            var property = entityType.FindProperty(group.ChangedAtPropertyName);
            if (property is null)
            {
                errors.Add(
                    $"The changed-at property {group.ChangedAtPropertyName} of the group '{group.Name}' of the data type {DisplayName} is not mapped in the model."
                );
            }
            else if (property.IsNullable)
            {
                errors.Add(
                    $"The changed-at property {group.ChangedAtPropertyName} of the group '{group.Name}' of the data type {DisplayName} must not be nullable in the model."
                );
            }
        }

        return errors;
    }

    internal sealed override SyncFieldChanges? ParseFields(JsonElement fields, SyncCommandKind kind, bool isServerWrite)
    {
        if (fields.ValueKind != JsonValueKind.Object)
        {
            return null;
        }

        var assignments = new Dictionary<SyncField<TRecord>, Action<TRecord>>();
        foreach (var member in fields.EnumerateObject())
        {
            if (
                !member.TryGetReadableName(out var name)
                || !(
                    Layout.DeviceFields.TryGetValue(name, out var field)
                    || (kind == SyncCommandKind.Create && Layout.CreateOnlyFields.TryGetValue(name, out field))
                    || (isServerWrite && Layout.WritableServerFields.TryGetValue(name, out field))
                )
                || assignments.ContainsKey(field)
                || !field.TryRead(member.Value, out var assignment)
            )
            {
                return null;
            }

            assignments.Add(field, assignment);
        }

        if (kind == SyncCommandKind.SetFields && assignments.Count == 0)
        {
            return null;
        }

        if (kind == SyncCommandKind.Create && !Layout.RequiredOnCreateFields.All(assignments.ContainsKey))
        {
            return null;
        }

        var groupChanges = new List<SyncGroupChange<TRecord>>();
        foreach (var group in Layout.Groups)
        {
            var namedFieldCount = group.Fields.Count(assignments.ContainsKey);
            if (namedFieldCount == 0)
            {
                continue;
            }

            if (namedFieldCount != group.Fields.Count)
            {
                return null;
            }

            groupChanges.Add(new SyncGroupChange<TRecord>(group, [.. group.Fields.Select(field => assignments[field])]));
        }

        return new SyncFieldChanges<TRecord>(groupChanges, AssignmentsOf(Layout.CreateOnlyFields.Values), AssignmentsOf(Layout.ServerFields));

        List<SyncFieldAssignment<TRecord>> AssignmentsOf(IEnumerable<SyncField<TRecord>> declaredFields) =>
            [.. declaredFields.Where(assignments.ContainsKey).Select(field => new SyncFieldAssignment<TRecord>(field, assignments[field]))];
    }

    internal sealed override async Task<SyncRecord?> FindTrackedAsync(
        MurmliDbContext context,
        Guid recordId,
        CancellationToken cancellationToken
    ) => await context.Set<TRecord>().AsTracking().SingleOrDefaultAsync(record => record.Id == recordId, cancellationToken);

    internal sealed override Task<int> CountInScopeAsync(MurmliDbContext context, Guid scopeId, CancellationToken cancellationToken) =>
        context.Set<TRecord>().CountAsync(record => record.ScopeId == scopeId, cancellationToken);

    internal sealed override async Task<string> ReadScopeLabelAsync(MurmliDbContext context, Guid scopeId, CancellationToken cancellationToken) =>
        await context
            .Set<TRecord>()
            .Where(record => record.Id == scopeId)
            .Select(Layout.ScopeLabel ?? throw new InvalidOperationException($"The data type {DisplayName} declares no scope label."))
            .SingleOrDefaultAsync(cancellationToken)
        ?? "";

    internal sealed override async Task<IReadOnlySet<Guid>> ReadReferencedMemberIdsAsync(
        MurmliDbContext context,
        Guid scopeId,
        IReadOnlyCollection<Guid> memberIds,
        CancellationToken cancellationToken
    )
    {
        IQueryable<Guid>? references = null;
        foreach (var field in Layout.ServerFields.Where(field => field.IsMemberReference))
        {
            var propertyName = field.PropertyName;
            var fieldReferences = context
                .Set<TRecord>()
                .Select(record => new { record.ScopeId, MemberId = EF.Property<Guid?>(record, propertyName) })
                .Where(reference => reference.ScopeId == scopeId && reference.MemberId != null && memberIds.Contains(reference.MemberId.Value))
                .Select(reference => reference.MemberId!.Value);
            references = references is null ? fieldReferences : references.Union(fieldReferences);
        }

        return references is null ? new HashSet<Guid>() : await references.ToHashSetAsync(cancellationToken);
    }

    internal sealed override SyncRecord CreateRecord(Guid recordId, Guid scopeId)
    {
        var record = new TRecord { Id = recordId, ScopeId = scopeId };
        foreach (var field in Layout.Fields)
        {
            field.SetDefault(record);
        }

        return record;
    }

    internal sealed override IReadOnlySet<string> ApplyChanges(SyncRecord record, SyncFieldChanges changes, DateTimeOffset commandTime, bool isNew)
    {
        var typedRecord = (TRecord)record;
        var typedChanges = (SyncFieldChanges<TRecord>)changes;
        var appliedProperties = new HashSet<string>(StringComparer.Ordinal);
        foreach (var change in typedChanges.Groups)
        {
            if (isNew || commandTime >= change.Group.GetChangedAt(typedRecord))
            {
                foreach (var assignment in change.Assignments)
                {
                    assignment(typedRecord);
                }

                change.Group.SetChangedAt(typedRecord, commandTime);
                appliedProperties.UnionWith(change.Group.Fields.Select(field => field.PropertyName));
            }
        }

        foreach (var assignment in typedChanges.ServerAssignments)
        {
            assignment.Apply(typedRecord);
            appliedProperties.Add(assignment.Field.PropertyName);
        }

        if (!isNew)
        {
            return appliedProperties;
        }

        foreach (var assignment in typedChanges.CreateOnlyAssignments)
        {
            assignment.Apply(typedRecord);
        }

        foreach (var group in Layout.Groups)
        {
            if (typedChanges.Groups.All(change => change.Group != group))
            {
                // A group the create did not send counts as never written, so every write of it wins regardless of arrival order
                group.SetChangedAt(typedRecord, DateTimeOffset.UnixEpoch);
            }

            appliedProperties.UnionWith(group.Fields.Select(field => field.PropertyName));
        }

        appliedProperties.UnionWith(Layout.CreateOnlyFields.Values.Select(field => field.PropertyName));
        return appliedProperties;
    }

    internal sealed override SyncRuleDecision EvaluateRules(SyncRecord record, SyncRuleInput input) =>
        Evaluate(new SyncRuleContext<TRecord>((TRecord)record, input));

    internal sealed override void ApplyFills(SyncRecord record, bool isNew, DateTimeOffset commandTime, Guid? actingMemberId, bool isSystemWrite)
    {
        var typedRecord = (TRecord)record;
        foreach (var field in Layout.ServerFields)
        {
            switch (field.Fill)
            {
                case SyncServerFill.CommandTimeOnCreate when isNew:
                case SyncServerFill.CommandTimeOnApply when isNew || !isSystemWrite:
                    field.SetFillValue(typedRecord, commandTime);
                    break;
                case SyncServerFill.ActingMemberOnCreate when isNew:
                case SyncServerFill.ActingMemberOnApply when isNew || !isSystemWrite:
                    field.SetFillValue(typedRecord, actingMemberId);
                    break;
            }
        }
    }

    internal sealed override string GetPrimaryKeyName(MurmliDbContext context) =>
        context.Model.FindEntityType(typeof(TRecord))!.FindPrimaryKey()!.GetName()!;

    internal sealed override async Task WriteRecordsAsync(
        MurmliDbContext context,
        Guid scopeId,
        long afterVersion,
        Guid[] includedIds,
        Utf8JsonWriter writer,
        ISet<Guid> writtenIds,
        CancellationToken cancellationToken
    )
    {
        var records = context
            .Set<TRecord>()
            .Where(record => record.ScopeId == scopeId && (record.Version > afterVersion || includedIds.Contains(record.Id)))
            .OrderBy(record => record.Id)
            .AsAsyncEnumerable();
        await foreach (var record in records.WithCancellation(cancellationToken))
        {
            writer.WriteStartObject();
            writer.WriteString("dataType", Name);
            writer.WriteString("id", record.Id);
            writer.WriteStartObject("fields");
            foreach (var field in Layout.SentFields)
            {
                field.Write(writer, record);
            }

            writer.WriteEndObject();
            writer.WriteEndObject();
            writtenIds.Add(record.Id);
        }
    }

    private static IEnumerable<string> GetDuplicates(IEnumerable<string> names) =>
        names.GroupBy(name => name, StringComparer.Ordinal).Where(group => group.Count() > 1).Select(group => group.Key);

    private SyncDataTypeLayout<TRecord> BuildLayout()
    {
        var builder = new SyncDataTypeBuilder<TRecord>();
        Define(builder);
        return builder.Build();
    }
}
