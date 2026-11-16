CLASS lhc_I_CONTMDE DEFINITION INHERITING FROM cl_abap_behavior_handler.
  PRIVATE SECTION.
    METHODS get_global_authorizations FOR GLOBAL AUTHORIZATION
      IMPORTING REQUEST requested_authorizations FOR ContMde RESULT result.

    METHODS postmde FOR MODIFY
      IMPORTING keys FOR ACTION ContMde~postmde RESULT result.

    METHODS GetDefaultsForMde FOR READ
      IMPORTING keys FOR FUNCTION ContMde~GetDefaultsForMde
      RESULT result.
ENDCLASS.

CLASS lhc_I_CONTMDE IMPLEMENTATION.

  METHOD get_global_authorizations.
  ENDMETHOD.


  METHOD GetDefaultsForMde.
    LOOP AT keys INTO DATA(key).
      APPEND VALUE #(
        %cid = key-%cid
        %param = VALUE #(
          TestRun             = abap_true
          TestWithJob         = abap_false
          UseDocumentDateRate = abap_false
        )
      ) TO result.
    ENDLOOP.
  ENDMETHOD.
  METHOD postmde.
    DATA(lo_posting) = NEW /eacm/cl_mde_posting( ).
    DATA lv_enqueued_total TYPE i.

    /eacm/cl_mde_posting_request=>clear_pending( ).
    /eacm/cl_mde_test_request=>clear_pending( ).

    LOOP AT keys ASSIGNING FIELD-SYMBOL(<key>).
      DATA(ls_selection) = VALUE /eacm/cl_mde_posting=>ty_selection(
        company_code             = <key>-%param-CompanyCode
        test_run                 = <key>-%param-TestRun
        document_date            = <key>-%param-DocumentDate
        posting_date             = <key>-%param-PostingDate
        accounting_document_type = <key>-%param-AccountingDocumentType
        assignment_rule          = <key>-%param-AssignmentRule
        assignment_reference     = <key>-%param-AssignmentReference
        text_rule                = <key>-%param-TextRule
        item_text                = <key>-%param-ItemText
        use_document_date_rate   = <key>-%param-UseDocumentDateRate
        defer_status_update      = abap_true ).

      IF <key>-%param-Agent IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <key>-%param-Agent )
          TO ls_selection-agent_range.
      ENDIF.

      IF <key>-%param-AgentType IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <key>-%param-AgentType )
          TO ls_selection-payment_type_range.
      ENDIF.

      IF <key>-%param-SalesOrganization IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <key>-%param-SalesOrganization )
          TO ls_selection-sales_org_range.
      ENDIF.

      IF <key>-%param-CommissionClass IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <key>-%param-CommissionClass )
          TO ls_selection-commission_class_range.
      ENDIF.

      IF <key>-%param-BillingDocument IS NOT INITIAL.
        APPEND VALUE #( sign = 'I' option = 'EQ' low = <key>-%param-BillingDocument )
          TO ls_selection-billing_document_range.
      ENDIF.
      IF <key>-%param-BillingDocumentDateFrom IS NOT INITIAL
         OR <key>-%param-BillingDocumentDateTo IS NOT INITIAL.
        APPEND VALUE #(
          sign   = 'I'
          option = COND #( WHEN <key>-%param-BillingDocumentDateTo IS INITIAL THEN 'EQ' ELSE 'BT' )
          low    = <key>-%param-BillingDocumentDateFrom
          high   = <key>-%param-BillingDocumentDateTo ) TO ls_selection-document_date_range.

      ENDIF.

      IF ls_selection-test_run <> abap_true.
        TRY.
            DATA(lv_enqueued_count) = /eacm/cl_mde_posting_request=>enqueue( ls_selection ).
            lv_enqueued_total += lv_enqueued_count.

            DATA(lv_queue_message) = COND string(
              WHEN lv_enqueued_count > 0
              THEN |Richieste MDE accodate: { lv_enqueued_count }. Il job verra pianificato al salvataggio.|
              ELSE 'Nessuna richiesta MDE accodata: righe gia contabilizzate o gia in elaborazione.' ).

            APPEND VALUE #(
              %cid = <key>-%cid
              %msg = new_message_with_text(
                severity = if_abap_behv_message=>severity-information
                text     = lv_queue_message ) ) TO reported-ContMde.

            APPEND VALUE #(
              %cid = <key>-%cid
              %param = VALUE #(
                Preview      = abap_false
                MessageType  = 'S'
                MessageText  = lv_queue_message
                PostedRows   = 0
                ErrorCount   = 0
                WarningCount = 0 ) ) TO result.

          CATCH cx_root INTO DATA(lx_enqueue).
            APPEND VALUE #( %cid = <key>-%cid ) TO failed-ContMde.
            APPEND VALUE #(
              %cid = <key>-%cid
              %msg = new_message_with_text(
                severity = if_abap_behv_message=>severity-error
                text     = lx_enqueue->get_text( ) ) ) TO reported-ContMde.
            APPEND VALUE #(
              %cid = <key>-%cid
              %param = VALUE #(
                Preview      = abap_false
                MessageType  = 'E'
                MessageText  = lx_enqueue->get_text( )
                PostedRows   = 0
                ErrorCount   = 1
                WarningCount = 0 ) ) TO result.
        ENDTRY.
        CONTINUE.
      ENDIF.

      IF <key>-%param-TestWithJob = abap_true.
        TRY.
            DATA(lv_test_uuid) = /eacm/cl_mde_test_request=>enqueue( ls_selection ).
            DATA(lv_test_message) = |Test MDE accodato: { lv_test_uuid }. Il job verra pianificato al salvataggio. Conservare questo identificativo per consultare gli esiti.|.
            APPEND VALUE #( %cid = <key>-%cid
              %msg = new_message_with_text(
                severity = if_abap_behv_message=>severity-information
                text = lv_test_message ) ) TO reported-ContMde.
            APPEND VALUE #( %cid = <key>-%cid
              %param = VALUE #( Preview = abap_true MessageType = 'S'
                MessageText = lv_test_message PostedRows = 0
                ErrorCount = 0 WarningCount = 0 ) ) TO result.
          CATCH cx_root INTO DATA(lx_test).
            APPEND VALUE #( %cid = <key>-%cid ) TO failed-ContMde.
            APPEND VALUE #( %cid = <key>-%cid
              %msg = new_message_with_text(
                severity = if_abap_behv_message=>severity-error
                text = lx_test->get_text( ) ) ) TO reported-ContMde.
            APPEND VALUE #( %cid = <key>-%cid
              %param = VALUE #( Preview = abap_true MessageType = 'E'
                MessageText = lx_test->get_text( ) PostedRows = 0
                ErrorCount = 1 WarningCount = 0 ) ) TO result.
        ENDTRY.
        CONTINUE.
      ENDIF.

      "Test sincrono: mantiene messaggi e risultato del percorso originale.
      DATA lt_posting_result TYPE /eacm/cl_mde_posting=>tt_result.
      TRY.
          lt_posting_result = lo_posting->run( ls_selection ).
        CATCH cx_root INTO DATA(lx_posting).
          APPEND VALUE #(
            type         = 'E'
            message_text = lx_posting->get_text( ) ) TO lt_posting_result.
      ENDTRY.

      DATA(lv_message_type) = COND symsgty(
        WHEN line_exists( lt_posting_result[ type = 'E' ] )
          OR line_exists( lt_posting_result[ type = 'A' ] )
          OR line_exists( lt_posting_result[ type = 'X' ] ) THEN 'E'
        WHEN line_exists( lt_posting_result[ type = 'W' ] ) THEN 'W'
        ELSE 'S' ).
      DATA(lv_error_count) = 0.
      DATA(lv_warning_count) = 0.
      DATA(lv_success_count) = 0.

      LOOP AT lt_posting_result INTO DATA(ls_posting_message).
        CASE ls_posting_message-type.
          WHEN 'E' OR 'A' OR 'X'.
            lv_error_count += 1.
          WHEN 'W'.
            lv_warning_count += 1.
        ENDCASE.
        IF ls_posting_message-success = abap_true.
          lv_success_count += ls_posting_message-source_count.
        ENDIF.

        APPEND VALUE #(
          %cid = <key>-%cid
          %msg = new_message_with_text(
            severity = SWITCH #( ls_posting_message-type
              WHEN 'E' THEN if_abap_behv_message=>severity-error
              WHEN 'A' THEN if_abap_behv_message=>severity-error
              WHEN 'X' THEN if_abap_behv_message=>severity-error
              WHEN 'W' THEN if_abap_behv_message=>severity-warning
              WHEN 'S' THEN if_abap_behv_message=>severity-success
              ELSE if_abap_behv_message=>severity-information )
            text = ls_posting_message-message_text ) ) TO reported-ContMde.
      ENDLOOP.

      DATA(lv_message_text) = COND string(
        WHEN lv_message_type = 'E'
        THEN |Contabilizzazione MDE terminata con errori: { lv_error_count }.|
        WHEN lv_message_type = 'W'
        THEN |Contabilizzazione MDE terminata con avvisi: { lv_warning_count }.|
        WHEN lv_success_count > 0
        THEN |Contabilizzazione MDE completata: { lv_success_count } righe sorgente aggiornate.|
        ELSE 'Contabilizzazione MDE completata.' ).

      IF lv_message_type = 'E'.
        APPEND VALUE #( %cid = <key>-%cid ) TO failed-ContMde.
      ENDIF.

      APPEND VALUE #(
        %cid = <key>-%cid
        %param = VALUE #(
          Preview      = abap_true
          MessageType  = lv_message_type
          MessageText  = lv_message_text
          PostedRows   = lv_success_count
          ErrorCount   = lv_error_count
          WarningCount = lv_warning_count ) ) TO result.
    ENDLOOP.

    IF lv_enqueued_total > 0.
      APPEND VALUE #(
        %msg = new_message_with_text(
          severity = if_abap_behv_message=>severity-information
          text = |Application Job MDE pianificato tra 30 secondi al salvataggio. Richieste totali: { lv_enqueued_total }.| ) )
        TO reported-ContMde.
    ENDIF.
  ENDMETHOD.
ENDCLASS.


CLASS lsc_I_CONTMDE DEFINITION INHERITING FROM cl_abap_behavior_saver.
  PROTECTED SECTION.
    METHODS finalize REDEFINITION.
    METHODS check_before_save REDEFINITION.
    METHODS save REDEFINITION.
    METHODS cleanup REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.
ENDCLASS.


CLASS lsc_I_CONTMDE IMPLEMENTATION.
  METHOD finalize.
  ENDMETHOD.

  METHOD check_before_save.
  ENDMETHOD.

  METHOD save.
    /eacm/cl_mde_posting_request=>save_pending( ).
    /eacm/cl_mde_test_request=>save_pending( ).
  ENDMETHOD.

  METHOD cleanup.
    /eacm/cl_mde_posting_request=>clear_pending( ).
    /eacm/cl_mde_test_request=>clear_pending( ).
  ENDMETHOD.

  METHOD cleanup_finalize.
    /eacm/cl_mde_posting_request=>clear_pending( ).
    /eacm/cl_mde_test_request=>clear_pending( ).
  ENDMETHOD.

ENDCLASS.

