/* Copyright © 2026 BestProject Team */
#ifndef GAME_CLIENT_TRAINING_CLIENT_H
#define GAME_CLIENT_TRAINING_CLIENT_H

// bestclient: Training stub - all methods are empty placeholders

class CTrainingClient
{
public:
void RenderTimer() {}
bool Active() const { return false; }
bool MovementLocked() const { return false; }
int SecondsLeft(int ClientId) const { return 0; }
bool DoorColor(int SwitchNumber, int From, int To, bool &Door) const { return false; }
void RenderWorld() {}
bool OriginalBugs() const { return false; }
void Predict(class CGameWorld &GameWorld) {}
bool Receive(const class CNetMsg_Sv_Broadcast *pMsg) { return false; }
};

#endif // GAME_CLIENT_TRAINING_CLIENT_H