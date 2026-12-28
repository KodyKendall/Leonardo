require 'rails_helper'

# A new app shows this page while Leo is between writing a migration and running it.
# It is not a crash, and the red "Something broke" page scared new customers away.
RSpec.describe LeonardoErrorPageMiddleware do
  around do |example|
    was = ENV['LEONARDO_ERROR_PAGE']
    ENV['LEONARDO_ERROR_PAGE'] = 'true'
    example.run
  ensure
    ENV['LEONARDO_ERROR_PAGE'] = was
  end

  let(:reporter) { class_double('LlamaBotRails::MothershipReporter', report_exception: nil).as_stubbed_const }

  before { reporter }

  def get(error, headers = {})
    status, response_headers, body = described_class.new(->(_env) { raise error })
                                                    .call(Rack::MockRequest.env_for('/inventory?page=2', headers))
    [status, response_headers, body.join]
  end

  let(:pending) { ActiveRecord::PendingMigrationError.new('Migrations are pending: 20270101_add_</script>_x.rb') }

  it 'shows a calm setup page for a pending migration, still as a 500' do
    status, headers, html = get(pending)

    expect(status).to eq(500)
    expect(headers['X-Leonardo-Setup']).to eq('pending')
    expect(html).to include('Leo is still setting up your app')
    expect(html).not_to include('Something broke')
    expect(html).not_to include('Application Trace')
  end

  it 'cannot be broken out of by the error text' do
    _, _, html = get(pending)

    expect(html.scan('</script>').size).to eq(1)
  end

  it 'reports the visit' do
    get(pending)

    expect(reporter).to have_received(:report_exception).once
  end

  # Rails' own error reporter runs inside the app, so a check that reached it would be
  # reported every few seconds for as long as the page is open.
  describe "the page's own checks" do
    def check
      app = ->(_env) { raise 'a setup check must not reach the app' }
      described_class.new(app).call(Rack::MockRequest.env_for('/inventory', 'HTTP_X_LEONARDO_SETUP_CHECK' => '1'))
    end

    it 'say "pending" while a migration is waiting, and report nothing' do
      allow(ActiveRecord::Migration).to receive(:check_all_pending!).and_raise(pending)
      status, headers, = check

      expect(status).to eq(204)
      expect(headers['X-Leonardo-Setup']).to eq('pending')
      expect(reporter).not_to have_received(:report_exception)
    end

    it 'say ready when nothing is waiting' do
      allow(ActiveRecord::Migration).to receive(:check_all_pending!)
      status, headers, = check

      expect(status).to eq(204)
      expect(headers).not_to have_key('X-Leonardo-Setup')
    end
  end

  it 'keeps the error page for a real crash, and always reports it' do
    status, headers, html = get(RuntimeError.new('boom'))

    expect(status).to eq(500)
    expect(headers).not_to have_key('X-Leonardo-Setup')
    expect(html).to include('Something broke').and include('boom')
    expect(reporter).to have_received(:report_exception).once
  end
end
