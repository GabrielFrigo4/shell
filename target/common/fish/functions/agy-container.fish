function agy-container -d "Executa agy em container isolado"
    runtime-exec -m container -- agy $argv
end
