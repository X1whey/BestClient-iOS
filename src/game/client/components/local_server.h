#ifndef GAME_CLIENT_COMPONENTS_LOCAL_SERVER_H
#define GAME_CLIENT_COMPONENTS_LOCAL_SERVER_H

#include <base/types.h>

#include <engine/shared/config.h>

#include <game/client/component.h>

#include <chrono>

#if defined(CONF_PLATFORM_IOS)
#include <atomic>
#include <memory>
#include <mutex>
#include <pthread.h>
#include <thread>
#include "../../../ios/ios_server.h"
#endif

class CLocalServer : public CComponentInterfaces
{
public:
	bool RunServer(const std::vector<const char *> &vpArguments);
	// bestclient
	bool RunTraining(const std::vector<const char *> &vpArguments);
	// bestclient
	void KillServer();
	bool IsServerRunning();
	int Port() const { return m_Port; }
	std::chrono::nanoseconds StartTime() const { return m_StartTime; }
	bool IsStarting() const { return m_WaitingForPort; }
	void Update();
	void RconAuthIfPossible();
	void Connect();
	void CancelConnect();

private:
	// bestclient
	bool m_Training = false;
	bool Launch(std::vector<const char *> vpArgumentsWithAuth);
	// bestclient
	void Reset();
	void WaitForPort();
	void OnServerStarted();

	char m_aRconPassword[sizeof(g_Config.m_SvRconPassword)] = "";
	// Port that the server reported after binding its socket, 0 until then
	int m_Port = 0;
	bool m_WaitingForPort = false;
	std::chrono::nanoseconds m_StartTime{0};
	std::chrono::nanoseconds m_NextPortCheck{0};
	bool m_ConnectRequested = false;

#if !defined(CONF_PLATFORM_ANDROID)
	PROCESS m_Process = INVALID_PROCESS;
#endif

#if defined(CONF_PLATFORM_IOS)
	pthread_t m_ServerThread{};
	std::atomic<bool> m_ServerThreadStarted{false};
	std::atomic<bool> m_ServerRunning{false};
	std::shared_ptr<SIosEmbeddedServerControl> m_pServerControl;
	std::mutex m_ControlMutex;
	static void *ServerThreadEntry(void *pArg);
#endif
};

#endif
