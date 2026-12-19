package main

base_ci_data := {"nixos": ["canalave", "sunnyshore"]}

valid_step(uses) := {"uses": uses}

cachix_step(continue_on_error) := {
	"uses": "cachix/cachix-action@982fc1dcbd6f7b2fc2fffb14df5755bd482f4a1d",
	"continue-on-error": continue_on_error,
}

base_workflows := [{
	"path": ".github/workflows/build-nixos.yml",
	"contents": {
		"jobs": {
			"plan": {"outputs": {"canalave": "true", "sunnyshore": "true"}},
			"build-canalave": {"steps": [
				valid_step("actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"),
				cachix_step(true),
			]},
			"build-sunnyshore": {"steps": [
				valid_step("actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"),
				cachix_step(true),
			]},
		},
	},
}]

test_valid_workflows_pass if {
	count(deny) == 0 with input as base_workflows with data.ci as base_ci_data
}

test_missing_host_job_denied if {
	msgs := deny with input as base_workflows with data.ci as {"nixos": ["canalave", "hearthome", "sunnyshore"]}
	count(msgs) == 2
}

test_cachix_without_continue_on_error_denied if {
	bad := [{
		"path": ".github/workflows/build-nixos.yml",
		"contents": {
			"jobs": {
				"plan": {"outputs": {"canalave": "true", "sunnyshore": "true"}},
				"build-canalave": {"steps": [cachix_step(false)]},
				"build-sunnyshore": {"steps": [cachix_step(true)]},
			},
		},
	}]
	msgs := deny with input as bad with data.ci as base_ci_data
	msgs == {".github/workflows/build-nixos.yml: job build-canalave cachix-action step must set continue-on-error: true"}
}

test_unpinned_action_denied if {
	bad := [{
		"path": ".github/workflows/build-nixos.yml",
		"contents": {
			"jobs": {
				"plan": {"outputs": {"canalave": "true", "sunnyshore": "true"}},
				"build-canalave": {"steps": [valid_step("actions/checkout@v4")]},
				"build-sunnyshore": {"steps": [cachix_step(true)]},
			},
		},
	}]
	msgs := deny with input as bad with data.ci as base_ci_data
	msgs == {".github/workflows/build-nixos.yml: job build-canalave action actions/checkout@v4 must pin a 40-char commit SHA"}
}
