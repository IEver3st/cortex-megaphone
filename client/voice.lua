-- Only pma-voice's public APIs own Mumble routing/proximity.
MegaphoneVoice = {}
function MegaphoneVoice.new(adapter)
    local V={adapter=adapter,active=false,saved=nil}
    function V:begin(range)
        if self.active then return false,'already_active' end
        local captured,state=pcall(self.adapter.capture)
        local checked,ready=pcall(self.adapter.ready)
        if not captured or type(state)~='table' or not checked or not ready then return false,'voice_unavailable' end
        if state.custom or state.disabled or state.radio then return false,'voice_busy' end
        self.saved=state
        -- Optional: only a pma-voice with setCallMuted can keep the PA out of phone calls.
        pcall(self.adapter.muteCall,true)
        local ok,err=pcall(self.adapter.override,range,true)
        if not ok then self:finish(); return false,tostring(err) end
        self.active=true
        return true
    end
    function V:finish()
        local state=self.saved
        self.active=false; self.saved=nil
        if not state then return true end
        -- Other resources' call mute leases survive removing this owner's lease.
        local ok,err=pcall(self.adapter.restore,state)
        pcall(self.adapter.muteCall,false)
        return ok,err
    end
    return V
end
