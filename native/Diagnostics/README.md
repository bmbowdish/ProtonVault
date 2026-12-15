# Steam live integration diagnostics

Run from the repository root:

    swiftc -parse-as-library native/Diagnostics/SteamProbe.swift -o /tmp/protonvault-steam-probe
    /tmp/protonvault-steam-probe

This read-only probe checks Steam's existing loopback debugging endpoint.
It does not enable debugging, change Steam launch flags, patch NotProton,
or call configuration setters. Only recognized local targets are inspected.

Live writes must remain disabled until account identity, current configuration
readback, compatibility tool validation, conflict detection and recovery have
been tested. An unavailable API must never trigger offline writes while Steam
is running. Saved presets must not be changed by background refresh.
