#pragma once

#include "config.h"
#include <Arduino.h>
#include <ArduinoJson.h>
#include <WebServer.h>

extern WebServer serverHTTP;

void setupWebServer();
void handleWebServer();
void handleCloudTasks();
