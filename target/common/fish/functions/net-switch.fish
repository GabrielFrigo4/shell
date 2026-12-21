function net-switch -d "Alterna a interface de saída ativa (universais: eth, wifi, usb, auto, status; explícitos: wlan, wifibox, <iface>)"
    _network_posix_dispatch net-switch $argv
end
