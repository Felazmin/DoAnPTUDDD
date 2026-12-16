using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace SportMatchAPI.Data;

public sealed class DesignTimeFactory : IDesignTimeDbContextFactory<SportMatchDbContext>
{
    public SportMatchDbContext CreateDbContext(string[] args)
    {
        var config = new ConfigurationBuilder().SetBasePath(Directory.GetCurrentDirectory())
            .AddJsonFile("appsettings.json", optional: true)
            .AddJsonFile("appsettings.Development.json", optional: true)
            .AddUserSecrets<DesignTimeFactory>(optional: true).AddEnvironmentVariables().Build();
        // Scaffolding migrations does not require a live server or credentials.
        var connection = config.GetConnectionString("SportMatchDb") ??
            "Server=localhost;Database=SportMatchDb;Integrated Security=True;Encrypt=True";
        return new SportMatchDbContext(new DbContextOptionsBuilder<SportMatchDbContext>()
            .UseSqlServer(connection).Options);
    }
}
