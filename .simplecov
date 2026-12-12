# SimpleCov configuration only; `SimpleCov.start "rails"` is called at the top of spec/spec_helper.rb. See docs/testing.md.
SimpleCov.configure do
  enable_coverage :branch
  skip %w[/spec/ /config/ /db/]

  group "Services", "app/services"
  group "Policies", "app/policies"

  # The floor is only enforced for a full-suite run (`bundle exec rspec` without arguments): a single file or
  # example always "drops" coverage. Raise it in the PR that raises coverage; lowering it needs a written reason
  # in the PR (docs/testing.md). Current values, rounded down: line 98.08, branch 96.15.
  minimum_coverage line: 98, branch: 96 if ARGV.empty?
end
