using System.Text;
using System.Threading.RateLimiting;
using BackRomo.API.Middlewares;
using BackRomo.Application.Interfaces;
using BackRomo.Application.Services;
using BackRomo.Infrastructure.Auth;
using BackRomo.Infrastructure.Data;
using BackRomo.Infrastructure.Repositories;
using BackRomo.Infrastructure.Services;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.IdentityModel.Tokens;
using Serilog;

using BackRomo.Application.DTOs.Reserva;
using BackRomo.Infrastructure.Data;
using Dapper;

SqlMapper.AddTypeHandler(new JsonTypeHandler<List<VehiculoItemDto>>());
SqlMapper.AddTypeHandler(new DateOnlyTypeHandler());
SqlMapper.AddTypeHandler(new NullableDateOnlyTypeHandler());
SqlMapper.AddTypeHandler(new TimeOnlyTypeHandler());
SqlMapper.AddTypeHandler(new NullableTimeOnlyTypeHandler());

var builder = WebApplication.CreateBuilder(args);

builder.Host.UseSerilog((ctx, config) =>
    config.ReadFrom.Configuration(ctx.Configuration));

// Conexión a base de datos — cambiar "DbProvider" en appsettings.json: "SqlServer" | "PostgreSQL"
var dbProvider     = builder.Configuration["DbProvider"] ?? "SqlServer";
var connectionString = builder.Configuration.GetConnectionString(dbProvider)!;
builder.Services.AddSingleton(new DbConnectionFactory(connectionString, dbProvider));

// Auth
builder.Services.AddScoped<IAuthRepository, AuthRepository>();
builder.Services.AddScoped<AuthService>();
builder.Services.AddSingleton<IJwtService, JwtService>();

// Clientes
builder.Services.AddScoped<IClienteRepository, ClienteRepository>();
builder.Services.AddScoped<ClienteService>();

// Configuracion
builder.Services.AddScoped<IConfiguracionRepository, ConfiguracionRepository>();
builder.Services.AddScoped<ConfiguracionService>();

// Agenda
builder.Services.AddScoped<IAgendaRepository, AgendaRepository>();
builder.Services.AddScoped<AgendaService>();

// Fecha local (zona horaria centralizada)
builder.Services.AddScoped<IFechaService, FechaService>();

// Reservas
builder.Services.AddScoped<IReservaRepository, ReservaRepository>();
builder.Services.AddScoped<ReservaService>();

// Operadores
builder.Services.AddScoped<IOperadorRepository, OperadorRepository>();
builder.Services.AddScoped<OperadorService>();

// Operaciones
builder.Services.AddScoped<IOperacionRepository, OperacionRepository>();
builder.Services.AddScoped<OperacionService>();

// Flota
builder.Services.AddScoped<IFlotaRepository, FlotaRepository>();
builder.Services.AddScoped<FlotaService>();

// Usuarios
builder.Services.AddScoped<IUsuarioRepository, UsuarioRepository>();
builder.Services.AddScoped<UsuarioService>();

// Reportes
builder.Services.AddScoped<IReporteRepository, ReporteRepository>();
builder.Services.AddScoped<ReporteService>();

// Google Maps
builder.Services.AddHttpClient<IGoogleMapsService, GoogleMapsService>();

// Controllers
builder.Services.AddControllers()
    .AddMvcOptions(options =>
    {
        options.ModelBindingMessageProvider.SetAttemptedValueIsInvalidAccessor((value, name) =>
            $"El valor '{value}' no es válido para el campo '{name}'.");
        options.ModelBindingMessageProvider.SetValueMustNotBeNullAccessor(name =>
            $"El campo '{name}' es requerido.");
        options.ModelBindingMessageProvider.SetNonPropertyAttemptedValueIsInvalidAccessor(value =>
            $"El valor '{value}' no es válido.");
    });
builder.Services.Configure<Microsoft.AspNetCore.Mvc.ApiBehaviorOptions>(options =>
{
    options.InvalidModelStateResponseFactory = ctx =>
    {
        var errores = ctx.ModelState
            .Where(e => e.Value?.Errors.Count > 0)
            .SelectMany(e => e.Value!.Errors.Select(x => x.ErrorMessage))
            .ToList();

        return new Microsoft.AspNetCore.Mvc.BadRequestObjectResult(new
        {
            exitoso = 0,
            mensaje = string.Join("\n", errores.Select(e => $"• {e}")),
        });
    };
});

// Swagger
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// JWT
var jwtConfig = builder.Configuration.GetSection("Jwt");
var key = Encoding.UTF8.GetBytes(jwtConfig["Key"]!);

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,
            ValidIssuer = jwtConfig["Issuer"],
            ValidAudience = jwtConfig["Audience"],
            IssuerSigningKey = new SymmetricSecurityKey(key),
            ClockSkew = TimeSpan.Zero
        };
    });

// builder.Services.AddAuthorizationBuilder()
//     .SetFallbackPolicy(new Microsoft.AspNetCore.Authorization.AuthorizationPolicyBuilder()
//         .RequireAuthenticatedUser()
//         .Build());

builder.Services.AddAuthorization();

// CORS (permite el front Angular en desarrollo)
builder.Services.AddCors(options =>
{
    options.AddDefaultPolicy(policy =>
    {
        policy.AllowAnyOrigin()
              .AllowAnyHeader()
              .AllowAnyMethod();
    });
});

// Request Timeouts
builder.Services.AddRequestTimeouts(options =>
{
    options.AddPolicy("corto", TimeSpan.FromSeconds(10));
    options.AddPolicy("largo",  TimeSpan.FromSeconds(30));
});

// Rate Limiting
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

    options.AddFixedWindowLimiter("login", config =>
    {
        config.PermitLimit          = 5;
        config.Window               = TimeSpan.FromMinutes(1);
        config.QueueProcessingOrder = QueueProcessingOrder.OldestFirst;
        config.QueueLimit           = 0;
    });

    options.AddFixedWindowLimiter("lectura", config =>
    {
        config.PermitLimit          = 100;
        config.Window               = TimeSpan.FromMinutes(1);
        config.QueueProcessingOrder = QueueProcessingOrder.OldestFirst;
        config.QueueLimit           = 0;
    });

    options.AddFixedWindowLimiter("escritura", config =>
    {
        config.PermitLimit          = 30;
        config.Window               = TimeSpan.FromMinutes(1);
        config.QueueProcessingOrder = QueueProcessingOrder.OldestFirst;
        config.QueueLimit           = 0;
    });
});

//Configuración zona horaria Npgsql
AppContext.SetSwitch("Npgsql.EnableLegacyTimestampBehavior", true);

var app = builder.Build();

app.UseSerilogRequestLogging();

app.UseCors();

app.UseMiddleware<ErrorHandlingMiddleware>();

// if (app.Environment.IsDevelopment())
// {
//     app.UseSwagger();
//     app.UseSwaggerUI();
// }

app.UseSwagger();
app.UseSwaggerUI();

app.UseRequestTimeouts();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();

app.MapControllers();

app.Run();
