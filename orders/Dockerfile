# ---------- Etapa 1: compilar con el SDK de .NET 8 ----------
FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src

# El .csproj primero: restore (NuGet) queda en caché
COPY orders.csproj ./
RUN dotnet restore

COPY . .
RUN dotnet publish -c Release -o /out --no-restore

# ---------- Etapa 2: ejecutar solo con el runtime de ASP.NET (más liviano) ----------
FROM mcr.microsoft.com/dotnet/aspnet:8.0
WORKDIR /app
COPY --from=build /out .

ENV PORT=3006
EXPOSE 3006

# Usuario sin privilegios que ya trae la imagen de .NET 8
USER app
ENTRYPOINT ["dotnet", "orders.dll"]
