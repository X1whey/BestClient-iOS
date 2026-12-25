#include <engine/discord.h>

class CDiscordStub : public IDiscord
{
	void Update(bool Enabled) override {}
	void ClearGameInfo() override {}
};

IDiscord *CreateDiscord()
{
	return new CDiscordStub();
}
