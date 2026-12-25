#!/usr/bin/env bash
# builds port/hw/gowdesk/gowdesk.exe (gitignored) from gowdesk.cs with the .NET Framework compiler
cd "$(dirname "$0")" && /c/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe -nologo -optimize -out:gowdesk.exe gowdesk.cs
