using Prometheus;
using FlashcardApp.Api.Endpoints;
using FlashcardApp.Core.Interfaces;
using FlashcardApp.Core.Services;
using FlashcardApp.Infrastructure.Persistence.Json;
using FlashcardApp.Infrastructure.Persistence.PostgreSQL;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddSingleton<IUserRepository>(_ =>
{
    var connectionString = builder.Configuration.GetConnectionString("Default");
    if (!string.IsNullOrWhiteSpace(connectionString))
    {
        return new PostgresUserRepository(connectionString);
    }
    var dataDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "FlashcardApp");
    return new JsonFileUserRepository(Path.Combine(dataDir, "users.json"));
});

builder.Services.AddSingleton<UserService>();
var app = builder.Build();
const int metricsPort = 9464;
app.UseRouting();
app.Use(async (context, next) =>
{
    var isMetricsPath = context.Request.Path.StartsWithSegments("/metrics", StringComparison.OrdinalIgnoreCase);
    if (isMetricsPath != (context.Connection.LocalPort == metricsPort))
    {
        context.Response.StatusCode = StatusCodes.Status404NotFound;
        return;
    }

    await next(context);
});
app.UseWhen(context => context.Connection.LocalPort != metricsPort, branch => branch.UseHttpMetrics());
app.MapMetrics();
app.MapHealthEndpoints();
app.Run();
