require 'rails_helper'

RSpec.describe CollectionImporter::CsvParser, type: :service do
  let(:user) { create(:user) }
  let(:collection) { create(:collection, user: user, collection_type: 'collection') }

  describe '#call' do
    context 'with valid CSV' do
      let(:csv_data) do
        <<~CSV
          Quantity,Name,Edition Code,Scryfall ID,Finish
          2,Lightning Bolt,2XM,#{SecureRandom.uuid},Normal
          1,Ad Nauseam,2XM,#{SecureRandom.uuid},Foil
        CSV
      end

      it 'returns success with rows queued count' do
        result = described_class.call(csv_data: csv_data, collection: collection, user: user)
        expect(result[:action]).to eq(:success)
        expect(result[:rows_queued]).to eq(2)
      end

      it 'enqueues ImportCollectionRowJob for each row' do
        expect {
          described_class.call(csv_data: csv_data, collection: collection, user: user)
        }.to have_enqueued_job(ImportCollectionRowJob).exactly(2).times
      end
    end

    context 'with alternate-cased headers' do
      let(:csv_data) do
        <<~CSV
          quantity,name,edition code,scryfall id,finish
          2,Lightning Bolt,2XM,#{SecureRandom.uuid},Normal
        CSV
      end

      it 'matches headers case-insensitively' do
        result = described_class.call(csv_data: csv_data, collection: collection, user: user)
        expect(result[:action]).to eq(:success)
        expect(result[:rows_queued]).to eq(1)
      end
    end

    context 'with "scryfall ID" header' do
      let(:csv_data) do
        <<~CSV
          Quantity,Name,Edition Code,scryfall ID,Finish
          1,Lightning Bolt,2XM,#{SecureRandom.uuid},Normal
        CSV
      end

      it 'matches the header' do
        result = described_class.call(csv_data: csv_data, collection: collection, user: user)
        expect(result[:action]).to eq(:success)
        expect(result[:rows_queued]).to eq(1)
      end
    end

    context 'with Archidekt modifier column instead of finish' do
      let(:foil_uuid) { SecureRandom.uuid }
      let(:normal_uuid) { SecureRandom.uuid }
      let(:csv_data) do
        <<~CSV
          Quantity,Name,Edition Code,Scryfall ID,Modifier
          1,Lightning Bolt,2XM,#{normal_uuid},Normal
          1,Ad Nauseam,2XM,#{foil_uuid},Foil
        CSV
      end

      it 'maps modifier to finish for foil detection' do
        expect(ImportCollectionRowJob).to receive(:perform_later)
          .with(collection.id, hash_including(finish: 'Normal'), skip_existing: false, batch_id: an_instance_of(String))
        expect(ImportCollectionRowJob).to receive(:perform_later)
          .with(collection.id, hash_including(finish: 'Foil'), skip_existing: false, batch_id: an_instance_of(String))

        described_class.call(csv_data: csv_data, collection: collection, user: user)
      end
    end

    context 'with missing required headers' do
      let(:csv_data) do
        <<~CSV
          Name,Edition Code
          Lightning Bolt,2XM
        CSV
      end

      it 'raises ArgumentError' do
        expect {
          described_class.call(csv_data: csv_data, collection: collection, user: user)
        }.to raise_error(ArgumentError, /scryfall id/)
      end
    end

    context 'with blank scryfall_id rows' do
      let(:csv_data) do
        <<~CSV
          Quantity,Name,Edition Code,Scryfall ID,Finish
          2,Lightning Bolt,2XM,,Normal
          1,Ad Nauseam,2XM,#{SecureRandom.uuid},Foil
        CSV
      end

      it 'skips rows with blank scryfall_id' do
        result = described_class.call(csv_data: csv_data, collection: collection, user: user)
        expect(result[:rows_queued]).to eq(1)
      end
    end

    context 'with a per-finish count export' do
      let(:csv_data) do
        <<~CSV
          Scryfall ID,Name,Edition Code,Collector Number,Quantity,Foil Quantity,Proxy Quantity,Proxy Foil Quantity
          #{SecureRandom.uuid},Lightning Bolt,2XM,141,0,0,2,1
          #{SecureRandom.uuid},Ad Nauseam,2XM,99,0,1,0,0
        CSV
      end

      it 'queues every count, including a row with no normal copies' do
        expect(ImportCollectionRowJob).to receive(:perform_later)
          .with(collection.id, hash_including(quantity: 0, foil_quantity: 0, proxy_quantity: 2, proxy_foil_quantity: 1),
                skip_existing: false, batch_id: an_instance_of(String))
        expect(ImportCollectionRowJob).to receive(:perform_later)
          .with(collection.id, hash_including(foil_quantity: 1), skip_existing: false, batch_id: an_instance_of(String))

        described_class.call(csv_data: csv_data, collection: collection, user: user)
      end

      it 'zeroes proxies and drops proxy-only rows when skipping proxies' do
        expect(ImportCollectionRowJob).to receive(:perform_later)
          .with(collection.id, hash_including(foil_quantity: 1, proxy_quantity: 0, proxy_foil_quantity: 0),
                skip_existing: false, batch_id: an_instance_of(String)).once

        result = described_class.call(csv_data: csv_data, collection: collection, user: user, skip_proxies: true)
        expect(result[:rows_queued]).to eq(1)
      end
    end

    context 'with zero quantity rows' do
      let(:csv_data) do
        <<~CSV
          Quantity,Name,Edition Code,Scryfall ID,Finish
          0,Lightning Bolt,2XM,#{SecureRandom.uuid},Normal
        CSV
      end

      it 'skips rows with zero quantity' do
        result = described_class.call(csv_data: csv_data, collection: collection, user: user)
        expect(result[:rows_queued]).to eq(0)
      end
    end
  end
end
