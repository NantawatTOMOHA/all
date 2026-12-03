local T = BridgeTask

BridgeTask.kinds.deposit = {}

BridgeTask.kinds.deposit.noTargets = true

function BridgeTask.kinds.deposit.available(body)
    return BridgeTask.DEPOSIT_ENABLED == 1
end

function BridgeTask.kinds.deposit.missing(body)
    return nil
end

function BridgeTask.kinds.deposit.update(body)
    if BridgeTask.DEPOSIT_ENABLED ~= 1 then return BridgeTask.finish() end
    if BridgeDeposit == nil or type(BridgeDeposit.update) ~= "function" then return BridgeTask.finish() end
    return BridgeDeposit.update(body)
end

function BridgeTask.kinds.deposit.leave(body)
    if BridgeDeposit ~= nil and type(BridgeDeposit.clear) == "function" then pcall(BridgeDeposit.clear) end
end
