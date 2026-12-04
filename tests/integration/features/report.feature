Feature: A finished run is a report
  In order to read a synthesis, a failure, or a refused result
  As an operator
  I want the journal to keep one full report per run

  A refused result is stored as failed. Its synthesis is empty and the briefs
  stay as they were. [RUN_ID] is the id just returned by analyze.
  [TIMESTAMP] is a present, non-empty instant.
  [SINCE:24h] is twenty-four hours before the until of the same input.

  Background:
    Given the file "[CURRENT_DIR]/prompts/reading.md" contains
      """
      Lis le mesh.
      """
    Given the service is running with the following configuration
      """
      kontiki:
        amqp:
          url: amqp://guest:guest@localhost/
        http:
          disable: true
        registration:
          disable: true
        peers:
          ai: kontiki-ai
      logging:
        version: 1
        disable_existing_loggers: false
        formatters:
          default:
            format: "%(asctime)s - %(name)s - %(levelname)s - %(message)s"
        handlers:
          file:
            class: logging.FileHandler
            formatter: default
            filename: "[CURRENT_DIR]/observer-report.log"
            level: INFO
        root:
          level: DEBUG
          handlers:
            - file
      app:
        sqlite_path: "[CURRENT_DIR]/observer.sqlite"
        cron: "0 0 1 1 *"
        prompt: "[CURRENT_DIR]/prompts/reading.md"
        run_timeout_seconds: 900
        recover_interval_seconds: 3600
      """

  Scenario: A completed manual run stores the synthesis and does not edit the brief
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Earth a suivi le rythme du brief. Aucun trou de données.",
          "observations": [
            {
              "kind": "behavior",
              "service": "earthquake-feed",
              "text": "Poll toutes les cinq minutes.",
              "severity": null,
              "flow_id": "a1b2",
              "exception_id": null,
              "context_id": null
            },
            {
              "kind": "anomaly",
              "service": "earthquake-feed",
              "text": "Les polls échouent en rafale depuis 06:10.",
              "severity": "severe",
              "flow_id": "b7c8",
              "exception_id": "ex-1",
              "context_id": null
            },
            {
              "kind": "knowledge",
              "service": "earth",
              "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
              "severity": null,
              "flow_id": null,
              "exception_id": null,
              "context_id": null
            }
          ],
          "brief_edits": [],
          "trait": "mixed"
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "ready",
        "trait": "mixed",
        "synthesis": "Earth a suivi le rythme du brief. Aucun trou de données.",
        "observations": [
          {
            "kind": "behavior",
            "service": "earthquake-feed",
            "text": "Poll toutes les cinq minutes.",
            "severity": null,
            "flow_id": "a1b2",
            "exception_id": null,
            "context_id": null
          },
          {
            "kind": "anomaly",
            "service": "earthquake-feed",
            "text": "Les polls échouent en rafale depuis 06:10.",
            "severity": "severe",
            "flow_id": "b7c8",
            "exception_id": "ex-1",
            "context_id": null
          },
          {
            "kind": "knowledge",
            "service": "earth",
            "text": "Le creux 02:00-04:00 UTC est le rythme normal.",
            "severity": null,
            "flow_id": null,
            "exception_id": null,
            "context_id": null
          }
        ],
        "brief_edits": [],
        "code": null,
        "message": null
      }
      """
    When I call the RPC get_brief on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"}
      }
      """
    Then the RPC response is
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "established": [],
        "hypotheses": []
      }
      """

  Scenario: An AI failure stores the code and leaves the synthesis empty
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """

  Scenario: A later failure does not replace a ready report
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When kontiki-ai returns the ai.run.failed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "code": "MAX_RUN_SECONDS",
        "message": "Run time limit exceeded: 180s"
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "ready",
        "trait": "stable",
        "synthesis": "Rien à signaler.",
        "observations": [],
        "brief_edits": [],
        "code": null,
        "message": null
      }
      """

  Scenario: A terminal for an unknown ref leaves the pending run
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "not-a-run",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "pending",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": null,
        "message": null
      }
      """

  Scenario: A trait outside the four values fails the run
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [],
          "brief_edits": [],
          "trait": "calm"
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "UNUSABLE_RESULT",
        "message": "Trait is not one of stable, improved, degraded, mixed."
      }
      """
    When I call the RPC get_brief on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"}
      }
      """
    Then the RPC response is
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "established": [],
        "hypotheses": []
      }
      """

  Scenario: A severity on a behavior fails the run
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "Rien à signaler.",
          "observations": [
            {
              "kind": "behavior",
              "service": "earthquake-feed",
              "text": "Poll toutes les cinq minutes.",
              "severity": "severe"
            }
          ],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "UNUSABLE_RESULT",
        "message": "Severity belongs only to anomaly."
      }
      """

  Scenario: An empty synthesis fails the run
    When I call the RPC analyze on the service with the following arguments
      """
      {
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]"
      }
      """
    Then the service opens a session to kontiki-ai and publishes the ai.run.requested event with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "profile": "ops",
        "instructions": "Lis le mesh.",
        "input": {
          "origin": "manual",
          "scope": {"kind": "group", "name": "earth"},
          "window": "24h",
          "since": "[SINCE:24h]",
          "until": "[TIMESTAMP]",
          "brief": {"established": [], "hypotheses": []},
          "question": null
        },
        "response_schema": {
          "type": "object",
          "additionalProperties": false,
          "required": ["synthesis", "observations", "brief_edits", "trait"],
          "properties": {
            "synthesis": {"type": "string", "minLength": 1},
            "trait": {"enum": ["stable", "improved", "degraded", "mixed"]},
            "observations": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["kind", "service", "text"],
                "properties": {
                  "kind": {"type": "string", "minLength": 1},
                  "service": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "severity": {"type": ["string", "null"]},
                  "flow_id": {"type": ["string", "null"]},
                  "exception_id": {"type": ["string", "null"]},
                  "context_id": {"type": ["string", "null"]}
                }
              }
            },
            "brief_edits": {
              "type": "array",
              "items": {
                "type": "object",
                "additionalProperties": false,
                "required": ["op", "scope"],
                "properties": {
                  "op": {"enum": ["add", "confirm", "revise", "reopen", "retire"]},
                  "scope": {
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["kind"],
                    "properties": {
                      "kind": {"enum": ["system", "group", "service"]},
                      "name": {"type": "string", "minLength": 1}
                    }
                  },
                  "id": {"type": "string", "minLength": 1},
                  "text": {"type": "string", "minLength": 1},
                  "question": {"type": "string", "minLength": 1},
                  "reason": {"type": "string", "minLength": 1}
                }
              }
            }
          }
        }
      }
      """
    When kontiki-ai returns the ai.run.completed event on the session with the following payload
      """
      {
        "ref": "[RUN_ID]",
        "result": {
          "synthesis": "",
          "observations": [],
          "brief_edits": [],
          "trait": "stable"
        }
      }
      """
    When I call the RPC get_report on the service with the following arguments
      """
      {
        "run_id": "[RUN_ID]"
      }
      """
    Then the RPC response is
      """
      {
        "id": "[RUN_ID]",
        "at": "[TIMESTAMP]",
        "origin": "manual",
        "scope": {"kind": "group", "name": "earth"},
        "window": "24h",
        "status": "failed",
        "trait": null,
        "synthesis": null,
        "observations": [],
        "brief_edits": [],
        "code": "UNUSABLE_RESULT",
        "message": "Synthesis is empty."
      }
      """
