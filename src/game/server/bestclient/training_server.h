/* Copyright © 2026 BestProject Team */
#ifndef GAME_SERVER_TRAINING_SERVER_H
#define GAME_SERVER_TRAINING_SERVER_H

// bestclient: Training stub - all methods are empty placeholders

inline auto &TrainingServer()
{
static class CTrainingServerStub
{
public:
bool Active() const { return false; }
void BeforeTick(class CGameContext &) {}
void AfterTick(class CGameContext &) {}
bool Passive(int ClientId) { return false; }
void StartMoving(class CGameContext &, int ClientId) {}
void Enter(class CGameContext &, int ClientId) {}
void Drop(class CGameContext &, int ClientId) {}
bool OwnsPlayer(int ClientId) { return false; }
void Retry(class CGameContext &, int ClientId) {}
void HandleChat(class CGameContext &, int ClientId, const char *pMessage) {}
void SetTeam(class CGameContext &, int ClientId, int Team) {}
bool OriginalBugs() const { return false; }
void ResetPlayers() {}
const char *AllowsMap(const char *pMapName) { return nullptr; }
} &Instance;
return Instance;
}

#endif // GAME_SERVER_TRAINING_SERVER_H