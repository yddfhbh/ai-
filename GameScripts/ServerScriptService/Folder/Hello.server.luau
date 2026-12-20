
print("로블록스 AI 코딩 연결 성공!")

game.Players.PlayerAdded:Connect(function(player)
    print(player.Name .. "님이 입장했습니다!")
end)
