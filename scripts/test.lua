-- RobaWare Hub: тестовый скрипт.
-- Проверяет, что хаб скрывается и выбранный скрипт запускается через loadstring.
pcall(function()
    game:GetService("StarterGui"):SetCore("SendNotification", {
        Title = "RobaWare Hub",
        Text = "Тестовый скрипт запущен. Хаб работает.",
        Duration = 6,
    })
end)
print("[RobaWare] test script loaded")
