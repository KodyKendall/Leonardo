require 'rails_helper'

# Show/hide password eyeball on the default sign-in page. The click behaviour is
# JavaScript (checked by hand per the test plan); this guards the markup it relies on.
RSpec.describe "Sign-in password show/hide toggle", type: :request do
  before { get new_user_session_path }

  let(:page) { Nokogiri::HTML(response.body) }

  it "starts with the password hidden and autofill intact" do
    field = page.at_css("input#user_password")

    expect(field).to be_present
    expect(field["type"]).to eq("password")
    expect(field["name"]).to eq("user[password]")
    expect(field["autocomplete"]).to eq("current-password")
  end

  it "has a non-submitting, labelled toggle button for the password field" do
    button = page.at_css("form#new_user button[data-password-toggle]")

    expect(button).to be_present
    expect(button["type"]).to eq("button")
    expect(button["aria-label"]).to eq("Show password")
    expect(button["aria-controls"]).to eq("user_password")
    expect(button["aria-pressed"]).to eq("false")
  end
end
