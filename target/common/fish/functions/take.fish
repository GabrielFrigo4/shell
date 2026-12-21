function take -d "Cria diretório e entra nele"
    mkdir -p -- $argv[1]; and cd -- $argv[1]
end
