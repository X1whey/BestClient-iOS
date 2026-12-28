/* Copyright © 2026 BestProject Team */
#ifndef GAME_CLIENT_TRAINING_EDITOR_H
#define GAME_CLIENT_TRAINING_EDITOR_H

// bestclient: Training stub - all methods are empty placeholders

class CTrainingEditor
{
public:
struct SObject
{
int m_Type = 0;
};
};

struct STrainingPoint { float x = 0, y = 0; };
struct STrainingRect { int x = 0, y = 0, w = 0, h = 0; };
struct STrainingScene { STrainingPoint m_Player; STrainingPoint m_Finish; STrainingPoint m_GhostPoint; bool m_Finish_valid = false; };

#endif // GAME_CLIENT_TRAINING_EDITOR_H