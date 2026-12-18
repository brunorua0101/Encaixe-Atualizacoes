$ErrorActionPreference='Stop'
Expand-Archive entrada.zip -DestinationPath .
$code=Get-Content windows/Program.cs -Raw
$begin=$code.IndexOf('    const string Releases')
$end=$code.IndexOf('    async Task Updates')
$methods=$code.Substring($begin,$end-$begin)
$methods=$methods.Substring(0,$methods.IndexOf('            var dir='))
$methods=$methods.Replace('typeof(Program).Assembly.GetName().Version!.ToString(3)','"0.0.0"')
dotnet new console --name Verificar --no-restore
@"
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
static class Program {
$methods
        }
        return file;
    }
    static async Task Main(){Console.WriteLine(await Online(true));}
}
"@ | Set-Content Verificar/Program.cs
dotnet run --project Verificar
if ($LASTEXITCODE -ne 0) {throw 'Verificação falhou'}
