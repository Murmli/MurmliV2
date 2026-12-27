using System.Xml.Linq;
using Microsoft.AspNetCore.DataProtection.Repositories;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Data;
using Murmli.Backend.Data.DataProtection;
using Npgsql;

namespace Murmli.Backend.Api.KeyRing;

internal sealed class KeyRingRepository(IServiceScopeFactory scopeFactory) : IXmlRepository
{
    public IReadOnlyCollection<XElement> GetAllElements()
    {
        using var scope = scopeFactory.CreateScope();
        return
        [
            .. scope
                .ServiceProvider.GetRequiredService<MurmliDbContext>()
                .Set<DataProtectionKey>()
                .AsNoTracking()
                .Select(key => key.Xml)
                .AsEnumerable()
                .Select(xml => XElement.Parse(xml)),
        ];
    }

    public void StoreElement(XElement element, string friendlyName)
    {
        using var scope = scopeFactory.CreateScope();
        var context = scope.ServiceProvider.GetRequiredService<MurmliDbContext>();
        context.Add(new DataProtectionKey { FriendlyName = friendlyName, Xml = element.ToString(SaveOptions.DisableFormatting) });
        try
        {
            context.SaveChanges();
        }
        // The name contains the new key's id, so a duplicate is the row of an earlier attempt whose answer was lost
        catch (DbUpdateException exception)
            when (exception.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        { }
    }
}
