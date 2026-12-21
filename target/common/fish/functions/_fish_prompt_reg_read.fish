function _fish_prompt_reg_read --argument-names key
    set -l p "/proc/registry/HKEY_LOCAL_MACHINE/SOFTWARE/Microsoft/Windows NT/CurrentVersion/$key"
    if test -r "$p"
        command tr -cd '[:print:]' < "$p" 2>/dev/null
    end
end
